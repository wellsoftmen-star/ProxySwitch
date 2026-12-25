import Foundation

// MARK: - 系统命令执行

let kNetworksetup = "/usr/sbin/networksetup"
let kCurl = "/usr/bin/curl"
let kRoute = "/sbin/route"

struct CommandResult {
    let exitCode: Int32
    let stdout: String
    let stderr: String

    var ok: Bool { exitCode == 0 }

    var errorMessage: String {
        let e = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        let o = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return e.isEmpty ? o : e
    }
}

@discardableResult
func runProcess(_ path: String, _ args: [String]) -> CommandResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    let outPipe = Pipe()
    let errPipe = Pipe()
    process.standardOutput = outPipe
    process.standardError = errPipe
    process.standardInput = FileHandle.nullDevice
    do {
        try process.run()
    } catch {
        return CommandResult(exitCode: -1, stdout: "", stderr: error.localizedDescription)
    }
    // 先读完输出再等待退出，避免管道缓冲区满导致死锁
    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return CommandResult(
        exitCode: process.terminationStatus,
        stdout: String(decoding: outData, as: UTF8.self),
        stderr: String(decoding: errData, as: UTF8.self)
    )
}

// MARK: - 数据模型

struct ProxyConfig {
    var enabled: Bool
    var webEnabled: Bool
    var secureEnabled: Bool
    var server: String
    var port: Int

    static let empty = ProxyConfig(enabled: false, webEnabled: false, secureEnabled: false, server: "", port: 0)
}

enum ProxyError: LocalizedError {
    case invalidAddress
    case invalidPort
    case noService
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidAddress:
            return "代理地址格式无效，请检查设置"
        case .invalidPort:
            return "端口需为 1–65535 之间的数字"
        case .noService:
            return "未找到可用的网络服务"
        case .commandFailed(let message):
            return message.isEmpty ? "系统命令执行失败" : message
        }
    }
}

// MARK: - networksetup 封装

enum ProxyService {

    /// 归一化用户输入的代理地址：去掉协议前缀、路径、多余的冒号。
    static func normalizeHost(_ raw: String) -> String {
        var host = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["http://", "https://", "socks5://", "socks://"]
        var changed = true
        while changed {
            changed = false
            let lower = host.lowercased()
            for prefix in prefixes where lower.hasPrefix(prefix) {
                host = String(host.dropFirst(prefix.count))
                changed = true
            }
        }
        if let slash = host.firstIndex(of: "/") {
            host = String(host[..<slash])
        }
        while host.hasSuffix("/") { host.removeLast() }
        return host
    }

    static func isValidHost(_ host: String) -> Bool {
        guard !host.isEmpty else { return false }
        guard !host.contains(where: { $0.isWhitespace }) else { return false }
        guard !host.contains("/") else { return false }
        // 不支持在地址栏里写端口或 IPv6 方括号形式，避免误用
        guard !host.contains(":") else { return false }
        return true
    }

    /// 列出所有已启用的网络服务（按系统顺序）。
    static func listServices() -> [String] {
        let r = runProcess(kNetworksetup, ["-listallnetworkservices"])
        guard r.ok else { return [] }
        var result: [String] = []
        for raw in r.stdout.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("An asterisk") { continue }
            if line.hasPrefix("*") { continue } // 服务被禁用
            result.append(line)
        }
        return result
    }

    /// 根据默认路由所在网卡，找到承载它的网络服务名。
    static func primaryService() -> String? {
        let route = runProcess(kRoute, ["-n", "get", "default"])
        var iface: String?
        for raw in route.stdout.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("interface:") {
                iface = String(line.dropFirst("interface:".count)).trimmingCharacters(in: .whitespaces)
            }
        }
        guard let device = iface, !device.isEmpty else { return nil }
        return serviceForDevice(device)
    }

    static func serviceForDevice(_ device: String) -> String? {
        let r = runProcess(kNetworksetup, ["-listnetworkserviceorder"])
        guard r.ok else { return nil }
        var currentService: String?
        for raw in r.stdout.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let close = line.range(of: ") "), line.hasPrefix("(") {
                let numberPart = line[line.index(after: line.startIndex)..<close.lowerBound]
                if !numberPart.isEmpty, numberPart.allSatisfy({ $0.isNumber }) {
                    currentService = String(line[close.upperBound...]).trimmingCharacters(in: .whitespaces)
                    continue
                }
            }
            if let service = currentService, let devRange = line.range(of: "Device:") {
                var dev = String(line[devRange.upperBound...])
                dev = dev.trimmingCharacters(in: CharacterSet(charactersIn: " )\t"))
                if dev == device { return service }
            }
        }
        return nil
    }

    /// choice 为 "auto" 时跟随当前主网络，否则使用指定服务（若已不存在则回退到自动）。
    static func resolveService(choice: String, services: [String]) -> String? {
        if choice != "auto", services.contains(choice) {
            return choice
        }
        if let primary = primaryService(), services.contains(primary) {
            return primary
        }
        if services.contains("Wi-Fi") {
            return "Wi-Fi"
        }
        return services.first
    }

    static func readConfig(service: String) -> ProxyConfig {
        let web = parseProxyOutput(runProcess(kNetworksetup, ["-getwebproxy", service]).stdout)
        let secure = parseProxyOutput(runProcess(kNetworksetup, ["-getsecurewebproxy", service]).stdout)
        let enabled = web.enabled || secure.enabled
        let server = !web.server.isEmpty ? web.server : secure.server
        let port = web.port != 0 ? web.port : secure.port
        return ProxyConfig(
            enabled: enabled,
            webEnabled: web.enabled,
            secureEnabled: secure.enabled,
            server: server,
            port: port
        )
    }

    private static func parseProxyOutput(_ text: String) -> (enabled: Bool, server: String, port: Int) {
        var enabled = false
        var server = ""
        var port = 0
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let v = value(of: "Enabled:", in: line) {
                let lower = v.lowercased()
                enabled = (lower == "yes" || lower == "1" || lower == "on")
            } else if let v = value(of: "Server:", in: line) {
                server = v
            } else if let v = value(of: "Port:", in: line) {
                port = Int(v) ?? 0
            }
        }
        return (enabled, server, port)
    }

    private static func value(of key: String, in line: String) -> String? {
        guard line.hasPrefix(key) else { return nil }
        return String(line.dropFirst(key.count)).trimmingCharacters(in: .whitespaces)
    }

    /// 开启 HTTP + HTTPS 系统代理。注意：`-setwebproxy` 本身就会把代理打开。
    static func enable(service: String, host: String, port: Int) throws {
        let h = normalizeHost(host)
        guard isValidHost(h) else { throw ProxyError.invalidAddress }
        guard (1...65535).contains(port) else { throw ProxyError.invalidPort }

        let p = String(port)
        // 先清掉可能与本次地址不一致的旧状态，避免中途失败时留下半开状态
        let steps: [[String]] = [
            ["-setwebproxystate", service, "off"],
            ["-setsecurewebproxystate", service, "off"],
            ["-setwebproxy", service, h, p],
            ["-setsecurewebproxy", service, h, p],
            ["-setwebproxystate", service, "on"],
            ["-setsecurewebproxystate", service, "on"],
        ]
        for step in steps {
            let r = runProcess(kNetworksetup, step)
            if !r.ok {
                // 回滚，尽量不留下半开状态
                _ = runProcess(kNetworksetup, ["-setwebproxystate", service, "off"])
                _ = runProcess(kNetworksetup, ["-setsecurewebproxystate", service, "off"])
                throw ProxyError.commandFailed(r.errorMessage)
            }
        }

        let cfg = readConfig(service: service)
        guard cfg.webEnabled && cfg.secureEnabled else {
            throw ProxyError.commandFailed("系统未确认代理已开启")
        }
        guard cfg.server == h, cfg.port == port else {
            throw ProxyError.commandFailed("代理地址写入后校验不一致")
        }
    }

    /// 关闭 HTTP + HTTPS 系统代理（保留地址配置，方便下次一键开启）。
    static func disable(service: String) throws {
        let steps: [[String]] = [
            ["-setwebproxystate", service, "off"],
            ["-setsecurewebproxystate", service, "off"],
        ]
        for step in steps {
            let r = runProcess(kNetworksetup, step)
            if !r.ok { throw ProxyError.commandFailed(r.errorMessage) }
        }
        let cfg = readConfig(service: service)
        guard !cfg.enabled else {
            throw ProxyError.commandFailed("系统未确认代理已关闭")
        }
    }
}

// MARK: - 代理连通性测试

struct ProxyTestResult {
    let ok: Bool
    let message: String
}

enum ProxyTester {
    /// 通过 HTTP 代理请求 Apple 的 captive 检测页，验证代理转发链路是否可用。
    static func test(host: String, port: Int) -> ProxyTestResult {
        let h = ProxyService.normalizeHost(host)
        guard ProxyService.isValidHost(h) else {
            return ProxyTestResult(ok: false, message: "代理不可用：地址格式无效")
        }
        guard (1...65535).contains(port) else {
            return ProxyTestResult(ok: false, message: "代理不可用：端口无效")
        }

        let r = runProcess(kCurl, [
            "-x", "http://\(h):\(port)",
            "--max-time", "6",
            "--connect-timeout", "4",
            "-s", "-o", "/dev/null",
            "-w", "%{http_code} %{time_total}",
            "http://captive.apple.com/hotspot-detect.html",
        ])

        let parts = r.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ").map(String.init)
        let code = parts.first.flatMap { Int($0) } ?? 0
        let seconds = parts.count > 1 ? (Double(parts[1]) ?? 0) : 0

        if r.exitCode == 0, code == 200 || code == 204 {
            let ms = max(1, Int((seconds * 1000).rounded()))
            return ProxyTestResult(ok: true, message: "代理可用 · \(ms) ms")
        }

        let detail: String
        switch r.exitCode {
        case 5: detail = "无法解析代理地址"
        case 7: detail = "无法连接到代理服务器"
        case 28: detail = "连接超时"
        case 35, 60: detail = "代理握手失败"
        default:
            let e = r.errorMessage
            detail = e.isEmpty ? "HTTP \(code)" : e
        }
        return ProxyTestResult(ok: false, message: "代理不可用：\(detail)")
    }
}

// MARK: - 登录时自动启动（LaunchAgent）

enum LoginItem {
    static let label = "com.magic.proxyswitch.launch"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func enable() throws {
        guard let exe = Bundle.main.executablePath else {
            throw ProxyError.commandFailed("无法获取程序路径")
        }
        let dir = plistURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [exe],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua",
            "EnvironmentVariables": ["PROXYSWITCH_AUTOSTART": "1"],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: plistURL, options: .atomic)
    }

    static func disable() throws {
        if FileManager.default.fileExists(atPath: plistURL.path) {
            try FileManager.default.removeItem(at: plistURL)
        }
    }
}
