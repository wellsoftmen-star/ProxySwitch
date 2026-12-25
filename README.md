# ProxySwitch（代理切换）

macOS 菜单栏小工具，一键开关系统 HTTP/HTTPS 代理（默认 `192.168.1.211:10809`）。

## 使用

- 应用已安装到 `/Applications/ProxySwitch.app`，双击即可启动（启动后自动弹出面板）。
- 常驻菜单栏：图标为「地球 + 状态圆点」，绿点 = 代理已开启，灰点 = 已关闭。
  - 左键点击：打开面板
  - 右键点击：快捷菜单（开启/关闭代理、测试连接、退出）
- 面板功能：
  - **开启代理 / 关闭代理**：写入并开关当前网络的 HTTP + HTTPS 系统代理
  - **测试连接**：通过代理访问检测页，显示延迟或失败原因
  - **设置**：代理地址、端口、网络服务（默认自动跟随当前主网络，如 Wi-Fi）、登录时自动启动
    - 修改会自动保存；代理开启期间改动地址后，点击面板里的「应用」立即生效

## 实现说明

- 原生 Swift（AppKit + SwiftUI），无第三方依赖；通过 `/usr/sbin/networksetup` 读写系统代理。
- 关闭代理只关闭开关，保留已写入的地址/端口。
- 修改代理地址或端口并重新开启时，会先关闭旧代理再写入新值，失败时回滚，不会留下半开状态。
- 「登录时自动启动」通过写入 `~/Library/LaunchAgents/com.magic.proxyswitch.launch.plist` 实现（开机时静默驻留菜单栏）。
- 设置保存在 `UserDefaults`（bundle id: `com.magic.proxyswitch`）。

## 重新编译 / 修改

```bash
cd ~/Desktop/proxy-switch
./build.sh      # 编译、生成图标、ad-hoc 签名并安装到 /Applications/ProxySwitch.app
```

源码文件：

| 文件 | 说明 |
| --- | --- |
| `ProxyCore.swift` | networksetup 封装、代理连通性测试、LaunchAgent 管理 |
| `ProxyModel.swift` | 状态模型与异步操作 |
| `ContentView.swift` | 面板界面（SwiftUI） |
| `main.swift` | 菜单栏图标、弹窗、右键菜单 |
| `make_icon.swift` | 生成应用图标 |
| `Info.plist` / `build.sh` | 打包配置与构建脚本 |
