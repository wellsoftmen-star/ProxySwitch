import AppKit
import SwiftUI
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private let model = ProxyModel()
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if terminateIfAlreadyRunning() { return }

        NSApp.setActivationPolicy(.accessory)

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        let hosting = NSHostingController(rootView: ContentView(model: model))
        // 让 NSPopover 随 SwiftUI 内容高度自动伸缩（展开设置、出现提示条时）
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
            let image = NSImage(systemSymbolName: "network", accessibilityDescription: "系统代理")?
                .withSymbolConfiguration(config)
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "系统代理"
        }

        model.$isEnabled
            .combineLatest(model.$activeHost, model.$activePort)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _ in self?.updateStatusItem() }
            .store(in: &cancellables)

        model.refresh()
        updateStatusItem()

        // 由 LaunchAgent 开机自启时静默驻留菜单栏；手动打开时直接把面板弹出来
        let autoStarted = ProcessInfo.processInfo.environment["PROXYSWITCH_AUTOSTART"] == "1"
        if !autoStarted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self = self, !self.popover.isShown else { return }
                self.showPopover()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPopover()
        return true
    }

    private func terminateIfAlreadyRunning() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter {
            $0.processIdentifier != getpid() && !$0.isTerminated
        }
        if others.isEmpty { return false }
        NSApp.terminate(nil)
        return true
    }

    // MARK: - 菜单栏图标

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        let dotColor: NSColor = model.isEnabled ? .systemGreen : .tertiaryLabelColor
        let dot = NSAttributedString(string: " ●", attributes: [
            .foregroundColor: dotColor,
            .font: NSFont.systemFont(ofSize: 8, weight: .bold),
        ])
        button.attributedTitle = dot
        if model.isEnabled {
            let addr = model.activeHost.isEmpty ? "" : "（\(model.activeHost):\(model.activePort)）"
            button.toolTip = "系统代理：已开启\(addr)"
        } else {
            button.toolTip = "系统代理：已关闭（点击打开面板）"
        }
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover(sender)
        }
    }

    // MARK: - 面板

    private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        model.refresh()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    // MARK: - 右键菜单

    private func showContextMenu() {
        if popover.isShown { popover.performClose(nil) }
        let menu = NSMenu()

        let toggle = NSMenuItem(title: model.isEnabled ? "关闭代理" : "开启代理",
                                action: #selector(menuToggleProxy(_:)), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        let test = NSMenuItem(title: "测试连接", action: #selector(menuTestProxy(_:)), keyEquivalent: "")
        test.target = self
        menu.addItem(test)

        menu.addItem(.separator())

        let show = NSMenuItem(title: "打开面板", action: #selector(menuShowPanel(_:)), keyEquivalent: "")
        show.target = self
        menu.addItem(show)

        let quit = NSMenuItem(title: "退出", action: #selector(menuQuit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuToggleProxy(_ sender: Any?) {
        model.setEnabled(!model.isEnabled)
    }

    @objc private func menuTestProxy(_ sender: Any?) {
        model.testConnection()
        showPopover()
    }

    @objc private func menuShowPanel(_ sender: Any?) {
        showPopover()
    }

    @objc private func menuQuit(_ sender: Any?) {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
