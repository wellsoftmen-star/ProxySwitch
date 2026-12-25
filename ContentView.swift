import SwiftUI

struct ContentView: View {
    @ObservedObject var model: ProxyModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            statusCard
            if let error = model.lastError {
                banner(icon: "exclamationmark.triangle.fill",
                       text: error,
                       color: .red,
                       actionTitle: nil,
                       action: nil)
            }
            if model.hasPendingChanges {
                banner(icon: "info.circle.fill",
                       text: "地址已修改，尚未应用到系统代理",
                       color: .orange,
                       actionTitle: "应用",
                       action: { model.applyPendingChanges() })
            }
            testRow
            settingsSection
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 368)
    }

    // MARK: - 顶部标题

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(model.isEnabled ? onGradient : offGradient)
                    .frame(width: 36, height: 36)
                Image(systemName: "network")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("系统代理")
                    .font(.system(size: 15, weight: .semibold))
                Text(networkSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)
            statusPill
        }
    }

    private var onGradient: LinearGradient {
        LinearGradient(colors: [Color.green, Color.green.opacity(0.72)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var offGradient: LinearGradient {
        LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.72)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var networkSubtitle: String {
        if model.activeService.isEmpty { return "未检测到可用的网络服务" }
        if model.serviceChoice == "auto" {
            return "当前网络：\(model.activeService)（自动）"
        }
        return "当前网络：\(model.activeService)"
    }

    private var statusPill: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(model.isEnabled ? Color.green : Color.secondary.opacity(0.55))
                .frame(width: 6, height: 6)
            Text(model.isEnabled ? "已开启" : "已关闭")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(model.isEnabled ? Color.green : Color.secondary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(model.isEnabled ? Color.green.opacity(0.14) : Color.primary.opacity(0.06))
        )
    }

    // MARK: - 主状态卡片

    private var statusCard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("HTTP / HTTPS 代理")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text(model.shownAddress)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .textSelection(.enabled)
                }
                Spacer(minLength: 4)
                Image(systemName: model.isEnabled ? "checkmark.shield.fill" : "shield")
                    .font(.system(size: 20))
                    .foregroundStyle(model.isEnabled ? Color.green : Color.secondary.opacity(0.55))
            }

            Button(action: { model.setEnabled(!model.isEnabled) }) {
                HStack(spacing: 7) {
                    if model.isBusy {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    } else {
                        Image(systemName: "power")
                            .font(.system(size: 12, weight: .bold))
                    }
                    Text(buttonTitle)
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(buttonBackground)
                )
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(model.isBusy)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var buttonTitle: String {
        if model.isBusy { return "正在应用…" }
        return model.isEnabled ? "关闭代理" : "开启代理"
    }

    private var buttonBackground: Color {
        if model.isBusy { return Color.gray.opacity(0.55) }
        return model.isEnabled ? Color.orange : Color.green
    }

    // MARK: - 提示条

    private func banner(icon: String, text: String, color: Color,
                        actionTitle: String?, action: (() -> Void)?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(color)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(color.opacity(0.15)))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(color.opacity(0.09))
        )
    }

    // MARK: - 测试连接

    private var testRow: some View {
        HStack(spacing: 10) {
            Button(action: { model.testConnection() }) {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.horizontal.circle")
                    Text("测试连接")
                }
                .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .disabled(model.isTesting)

            testResultView
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var testResultView: some View {
        switch model.testState {
        case .idle:
            Text("检测代理能否访问外网")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        case .testing:
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text("测试中…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        case .success(let message):
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                Text(message).lineLimit(1)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.green)
        case .failure(let message):
            HStack(spacing: 4) {
                Image(systemName: "xmark.circle.fill")
                Text(message).lineLimit(1).truncationMode(.tail)
            }
            .font(.system(size: 11))
            .foregroundStyle(.red)
            .help(message)
        }
    }

    // MARK: - 设置

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: {
                withAnimation(.easeInOut(duration: 0.16)) {
                    model.showSettings.toggle()
                }
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "gearshape")
                    Text("设置")
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .rotationEffect(.degrees(model.showSettings ? 180 : 0))
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if model.showSettings {
                settingsPanel
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                fieldLabel("代理地址")
                TextField("例如 192.168.1.211", text: $model.host)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
            }

            HStack(spacing: 8) {
                fieldLabel("端口")
                TextField("10809", text: $model.portText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .frame(width: 96)
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                fieldLabel("网络服务")
                Picker("", selection: $model.serviceChoice) {
                    Text("自动检测").tag("auto")
                    ForEach(model.services, id: \.self) { service in
                        Text(service).tag(service)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .font(.system(size: 12))
                .onChange(of: model.serviceChoice) { _ in
                    model.applyServiceChoiceChange()
                }
                Spacer(minLength: 0)
            }

            Toggle(isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }
            )) {
                Text("登录时自动启动")
                    .font(.system(size: 12))
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Text("修改会自动保存，下次开启代理时生效；代理已开启时改动地址，请点击上方「应用」。")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(width: 56, alignment: .leading)
    }

    // MARK: - 底部

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }

    private var footer: some View {
        HStack {
            Text("v\(appVersion) · 设置自动保存 · 菜单栏图标可随时打开")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 6)
            Button("退出程序") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .fixedSize()
        }
    }
}
