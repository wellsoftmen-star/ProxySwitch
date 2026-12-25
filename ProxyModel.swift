import Foundation
import Combine
import AppKit

enum ConnectionTestState: Equatable {
    case idle
    case testing
    case success(String)
    case failure(String)
}

final class ProxyModel: ObservableObject {

    private static let keyHost = "proxyHost"
    private static let keyPort = "proxyPort"
    private static let keyService = "proxyService"

    // 系统代理的真实状态
    @Published private(set) var isEnabled = false
    @Published private(set) var activeService = ""
    @Published private(set) var activeHost = ""
    @Published private(set) var activePort = 0
    @Published private(set) var services: [String] = []
    @Published private(set) var isBusy = false
    @Published private(set) var lastError: String?
    @Published private(set) var launchAtLogin: Bool = LoginItem.isEnabled
    @Published var testState: ConnectionTestState = .idle
    @Published var showSettings = false

    // 用户设置（自动持久化到 UserDefaults）
    @Published var host: String {
        didSet {
            defaults.set(host, forKey: Self.keyHost)
            if oldValue != host { resetTestState() }
        }
    }
    @Published var portText: String {
        didSet {
            defaults.set(portText, forKey: Self.keyPort)
            if oldValue != portText { resetTestState() }
        }
    }
    @Published var serviceChoice: String {
        didSet { defaults.set(serviceChoice, forKey: Self.keyService) }
    }

    private let defaults = UserDefaults.standard
    private let queue = DispatchQueue(label: "com.magic.proxyswitch.work", qos: .userInitiated)

    init() {
        let d = UserDefaults.standard
        let savedHost = (d.string(forKey: Self.keyHost) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let savedPort = (d.string(forKey: Self.keyPort) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let savedService = d.string(forKey: Self.keyService) ?? "auto"
        self.host = savedHost.isEmpty ? "192.168.1.211" : savedHost
        self.portText = savedPort.isEmpty ? "10809" : savedPort
        self.serviceChoice = savedService
    }

    // MARK: - 派生状态

    var port: Int? {
        let t = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let p = Int(t), (1...65535).contains(p) else { return nil }
        return p
    }

    var normalizedHost: String { ProxyService.normalizeHost(host) }

    /// 主卡片显示的代理地址：开启时显示系统里实际生效的地址。
    var shownAddress: String {
        if isEnabled, !activeHost.isEmpty {
            return "\(activeHost):\(activePort)"
        }
        let h = normalizedHost
        let p = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(h.isEmpty ? "未设置" : h):\(p.isEmpty ? "—" : p)"
    }

    var isTesting: Bool {
        if case .testing = testState { return true }
        return false
    }

    private func resetTestState() {
        if testState != .idle { testState = .idle }
    }

    // MARK: - 读取系统状态

    func refresh() {
        let choice = serviceChoice
        queue.async { [weak self] in
            let services = ProxyService.listServices()
            var usedChoice = choice
            if usedChoice != "auto", !services.contains(usedChoice) {
                usedChoice = "auto"
            }
            let service = ProxyService.resolveService(choice: usedChoice, services: services)
            let state = service.map { ProxyService.readConfig(service: $0) } ?? .empty

            DispatchQueue.main.async {
                guard let self = self else { return }
                self.services = services
                if self.serviceChoice != usedChoice { self.serviceChoice = usedChoice }
                if let service = service { self.activeService = service }
                self.isEnabled = state.enabled
                self.activeHost = state.server
                self.activePort = state.port
            }
        }
    }

    // MARK: - 开关代理

    func setEnabled(_ on: Bool) {
        guard !isBusy else { return }
        let choice = serviceChoice

        if on {
            let h = normalizedHost
            guard ProxyService.isValidHost(h) else {
                lastError = ProxyError.invalidAddress.errorDescription
                return
            }
            guard let p = port else {
                lastError = ProxyError.invalidPort.errorDescription
                return
            }
            lastError = nil
            isBusy = true
            queue.async { [weak self] in
                var errorText: String?
                var services: [String] = []
                var service: String?
                var state = ProxyConfig.empty
                do {
                    services = ProxyService.listServices()
                    guard let svc = ProxyService.resolveService(choice: choice, services: services) else {
                        throw ProxyError.noService
                    }
                    service = svc
                    try ProxyService.enable(service: svc, host: h, port: p)
                    state = ProxyService.readConfig(service: svc)
                } catch {
                    errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    if let svc = service { state = ProxyService.readConfig(service: svc) }
                }
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.isBusy = false
                    if !services.isEmpty { self.services = services }
                    if let svc = service { self.activeService = svc }
                    self.isEnabled = state.enabled
                    self.activeHost = state.server
                    self.activePort = state.port
                    self.lastError = errorText
                    if errorText == nil, self.host != h { self.host = h }
                }
            }
        } else {
            lastError = nil
            isBusy = true
            queue.async { [weak self] in
                var errorText: String?
                var service: String?
                var state = ProxyConfig.empty
                do {
                    let services = ProxyService.listServices()
                    guard let svc = ProxyService.resolveService(choice: choice, services: services) else {
                        throw ProxyError.noService
                    }
                    service = svc
                    try ProxyService.disable(service: svc)
                    state = ProxyService.readConfig(service: svc)
                } catch {
                    errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    if let svc = service { state = ProxyService.readConfig(service: svc) }
                }
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.isBusy = false
                    if let svc = service { self.activeService = svc }
                    self.isEnabled = state.enabled
                    self.activeHost = state.server
                    self.activePort = state.port
                    self.lastError = errorText
                }
            }
        }
    }

    // MARK: - 切换网络服务（仅设置页使用）

    func applyServiceChoiceChange() {
        guard !isBusy else { return }
        guard isEnabled else {
            refresh()
            return
        }
        let choice = serviceChoice
        let h = normalizedHost
        guard ProxyService.isValidHost(h), let p = port else {
            refresh()
            return
        }
        let oldService = activeService
        lastError = nil
        isBusy = true
        queue.async { [weak self] in
            var errorText: String?
            var services: [String] = []
            var newService: String?
            do {
                services = ProxyService.listServices()
                guard let svc = ProxyService.resolveService(choice: choice, services: services) else {
                    throw ProxyError.noService
                }
                newService = svc
                if svc != oldService {
                    if !oldService.isEmpty { try? ProxyService.disable(service: oldService) }
                    try ProxyService.enable(service: svc, host: h, port: p)
                }
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            let state = newService.map { ProxyService.readConfig(service: $0) } ?? .empty
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isBusy = false
                if !services.isEmpty { self.services = services }
                if let svc = newService { self.activeService = svc }
                self.isEnabled = state.enabled
                self.activeHost = state.server
                self.activePort = state.port
                self.lastError = errorText
            }
        }
    }

    /// 代理开启中，但设置里的地址/端口与系统当前生效值不一致。
    var hasPendingChanges: Bool {
        guard isEnabled else { return false }
        guard let p = port, ProxyService.isValidHost(normalizedHost) else { return false }
        return normalizedHost != activeHost || p != activePort
    }

    /// 把设置里修改后的地址/端口立即应用到已开启的代理上。
    func applyPendingChanges() {
        guard !isBusy else { return }
        let h = normalizedHost
        guard ProxyService.isValidHost(h) else {
            lastError = ProxyError.invalidAddress.errorDescription
            return
        }
        guard port != nil else {
            lastError = ProxyError.invalidPort.errorDescription
            return
        }
        setEnabled(true)
    }

    // MARK: - 连通性测试

    func testConnection() {
        guard !isTesting else { return }
        let h = normalizedHost
        guard ProxyService.isValidHost(h), let p = port else {
            testState = .failure("请先填写正确的代理地址和端口")
            return
        }
        testState = .testing
        queue.async { [weak self] in
            let result = ProxyTester.test(host: h, port: p)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.testState = result.ok ? .success(result.message) : .failure(result.message)
            }
        }
    }

    // MARK: - 登录时自动启动

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
                try LoginItem.enable()
            } else {
                try LoginItem.disable()
            }
            launchAtLogin = LoginItem.isEnabled
            if on, !launchAtLogin {
                lastError = "设置登录时自动启动失败"
            }
        } catch {
            launchAtLogin = LoginItem.isEnabled
            lastError = "设置登录时自动启动失败：\(error.localizedDescription)"
        }
    }
}
