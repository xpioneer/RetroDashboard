# RetroDashboard

macOS 全屏复古 Dashboard（旧款 macOS Dashboard 风格），Swift + AppKit/SwiftUI，不需要 Xcode。

- **真全屏**：打开面板时隐藏系统顶部菜单栏和 Dock（`NSApp.presentationOptions = [.hideMenuBar, .hideDock]`），窗口层级 25 高于原菜单栏(24)/Dock(20)，桌面图标和窗口都被毛玻璃盖住；关闭时自动恢复
- **全屏背景液态玻璃**：窗口层叠三层原生视图——底层 `NSVisualEffectView(.hudWindow, .behindWindow)` 模糊桌面与后方窗口，中层 macOS 26 的 `NSGlassEffectView(.clear, cornerRadius: 0, 淡 Aqua tint)` 折射这层模糊结果，顶层 `NSHostingView` 保持 UI 清晰。`NSGlassEffectView` 没有 `behindWindow` API，只能取样同窗口内后方视图，所以必须这样分层；遮盖层不透明度由 `backdropOpacity = 0.40` 控制，半透明可透出后方窗口/桌面（类似通知中心）；设 `RETRO_DASHBOARD_LIQUID_BG=0` 可退回纯毛玻璃对比
- **液态玻璃**：macOS 26+ 上搜索框、底部状态栏、`+` 按钮使用 SwiftUI `.glassEffect`（`.regular.interactive()`、淡 Aqua 蓝 tint），各自独立 `GlassEffectContainer` 产生折射/融合；**分页区内的 app 平时完全透明、无边框，鼠标悬浮到单个 app 上才浮出液态玻璃**——只给 hover 的那一个格子加 `.glassEffect`，避免 macOS 26 窗口级合成层让整片内容绕过 `ScrollView` 裁剪浮到搜索框上方。旧系统回退到 `.regularMaterial`，不破坏 `.macOS(.v14)` 部署目标
- **等比缩放**：以 1512×982（14" MacBook Pro 默认逻辑分辨率）为 1.0 基准，`uiScale(for:)` 按屏幕宽高取较小比值（限幅 0.85–2.2），搜索框尺寸、输入字号、app 名称、翻页指示器与 `+` 按钮同步放大，上下留白也联动，避免大屏上控件显小
- **布局**：顶部内凹玻璃搜索框、中部**横向分页 slide**（固定 6×4 = 24 个/页，6×4 槽位铺满屏幕，app 格子与图标占槽位 60%、留白更舒展，左右滑动切换）、旧 Dashboard 风格的页码圆点 + 左右箭头、底部等宽状态栏、左下角 `+` 按钮（重新扫描应用）
- **交互**：`⌥ Space` 显示/隐藏，`←→` 翻页（搜索框为空时）、`↑↓` 跨页选择，`⏎` 打开，`Esc` 关闭；点击 app 之外的任意空白处（含分页区内的空白）即关闭，还原旧版 Dashboard 的点击退出手感
- **过渡动画**：展开时窗口淡入 + 内容从 1.06 缩到 1.0，关闭时反向淡出放大（0.18–0.22s），用 `animationToken` 防止快速反复切换时旧回调打乱状态
- **搜索**：应用名（中英文）、全拼、拼音首字母，按匹配度排序。例如 `wx` → 微信，`wyy` → 网易云音乐，`vsc` → VS Code

## Run

改完代码**一定要先杀掉旧进程**再启动，否则跑的还是旧二进制：

```bash
killall -9 RetroDashboard 2>/dev/null || true
swift run
```

VS Code 里按 `F5` 也可以（`preLaunchTask` 会自动 kill + build）。

## 一个重要的坑：activationPolicy

SwiftUI `App` 只声明 `Settings` scene、且 `swift run` 产物没有 `Info.plist` 时，
`NSApplication.activationPolicy` 默认是 **`.prohibited`**。这种进程窗口能画出来，
但**永远不能成为 active app、窗口永远不是 key window，键盘事件根本不会投递进来** ——
搜索框无论用 SwiftUI `TextField`、`@FocusState`、还是 `NSTextField` + `makeFirstResponder`
都收不到任何字符。

修复在 `AppDelegate.applicationWillFinishLaunching`：

```swift
NSApp.setActivationPolicy(.regular)   // 可激活、窗口可成为 key window
```

用 `.regular` 而不是 `.accessory` 的原因：`NSApp.presentationOptions = [.hideMenuBar, .hideDock]`
只在 `.regular` 下才真正隐藏顶部菜单栏和 Dock（`.accessory` 下设置了不生效，
用 `CGWindowListCopyWindowInfo` 实测确认菜单栏/Dock 依然在屏）。

## 排查工具

```bash
# 模拟"从别的 App 用热键唤起"，打印焦点链路 + 合成一次 'a' 按键做端到端自检
RETRO_DASHBOARD_DIAG=1 ./.build/debug/RetroDashboard
```

正常输出应包含 `isActive=true`、`policy=0`、`panel.level=25 presentationOptions=10`、
`keyWindow=DashboardPanel`、`模拟按键 'a': '' -> 'a'  ✅ 输入链路已打通`。

```bash
# 启动即展开面板，方便调界面（不用按快捷键）
RETRO_DASHBOARD_AUTOSHOW=1 ./.build/debug/RetroDashboard
```

## 源码结构

| 文件 | 作用 |
|---|---|
| `RetroDashboardApp.swift` | 入口、全局热键、**activationPolicy 修复**、调试开关 |
| `DashboardController.swift` | 全屏 `NSPanel`、键盘事件、焦点诊断 |
| `DashboardMainView.swift` | 全屏布局、搜索框、横向分页、页码指示器 |
| `DashboardLayout.swift` | `uiScale` / `topSpacing` / `SlideMetrics` 等布局尺寸计算（调大小、列数、边距来这里） |
| `GlassModifiers.swift` | macOS 26 液态玻璃兼容封装（旧系统回退普通玻璃） |
| `AppTile.swift` | 单个 app 格子视图 |
| `SearchField.swift` | `NSTextField` 包装，每次显示强制夺回第一响应者 |
| `DashboardState.swift` | 应用扫描、拼音索引、搜索排序、启动应用 |
