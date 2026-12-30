import Cocoa
import SwiftUI

extension Notification.Name {
    /// 面板每次显示时广播，用于让搜索框重新夺取键盘焦点
    static let dashboardDidShow = Notification.Name("RetroDashboard.didShow")
}

final class DashboardPanel: NSPanel {

    // 无边框窗口默认不能成为 key window，必须打开
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        DashboardController.shared.closeDashboard()
    }
}

@MainActor
final class DashboardController {

    static let shared = DashboardController()

    let state = DashboardState()

    private var dashboardWindow: DashboardPanel?
    private var keyMonitor: Any?
    private var previousApp: NSRunningApplication?
    /// 淡入淡出动画的序列号，用来忽略被打断的旧动画回调
    private var animationToken = 0

    var isVisible: Bool { dashboardWindow?.isVisible ?? false }

    // MARK: - 生命周期

    func toggleDashboard() {
        if isVisible {
            closeDashboard()
        } else {
            showDashboard()
        }
    }

    func closeDashboard() {
        closeDashboard(restoreFocus: true)
    }

    /// - Parameter restoreFocus: 启动 App 时传 false，避免把焦点抢回原来的程序
    func closeDashboard(restoreFocus: Bool) {
        guard let window = dashboardWindow, window.isVisible else { return }

        stopKeyMonitor()
        NSCursor.arrow.set()  // 防止关闭瞬间残留手型指针
        animationToken += 1
        let token = animationToken

        // 反向动画：正常大小 → 略放大 + 淡出，结束后再真正隐藏并恢复系统 UI
        state.isPresented = false
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            window.animator().alphaValue = 0
        }) {
            Task { @MainActor [weak self] in
                guard let self, token == self.animationToken else { return }
                window.orderOut(nil)
                window.alphaValue = 1
                // 恢复菜单栏和 Dock
                NSApp.presentationOptions = []
                self.state.reset()

                if restoreFocus {
                    self.previousApp?.activate()
                }
                self.previousApp = nil
            }
        }
    }

    func showDashboard() {
        guard let screen = NSScreen.main else { return }

        let window = dashboardWindow ?? makeWindow(screen: screen)
        dashboardWindow = window
        animationToken += 1
        let token = animationToken

        // 记录切换前的前台 App，关闭时还回去
        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = front
        }

        // 先以透明 + 放大状态出现，下一帧再过渡到正常大小并淡入
        state.isPresented = false
        window.alphaValue = 0
        window.setFrame(screen.frame, display: true)
        // 隐藏系统菜单栏与 Dock，让面板真正覆盖整个屏幕（旧款 macOS Dashboard 的效果）
        NSApp.presentationOptions = [.hideMenuBar, .hideDock]
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)

        startKeyMonitor()
        state.loadIfNeeded()

        // 关键：通知搜索框重新成为第一响应者（不能只靠 onAppear）
        NotificationCenter.default.post(name: .dashboardDidShow, object: nil)

        DispatchQueue.main.async {
            guard token == self.animationToken else { return }
            self.state.isPresented = true
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                window.animator().alphaValue = 1
            }) {
                Task { @MainActor [weak self] in
                    guard let self, token == self.animationToken else { return }
                    window.alphaValue = 1
                }
            }
        }
    }

    /// 诊断：打印键盘焦点链路的真实状态
    func dumpDiagnostics() {
        guard let window = dashboardWindow else {
            print("[DIAG] dashboardWindow == nil")
            return
        }
        print("[DIAG] NSApp.isActive=\(NSApp.isActive) policy=\(NSApp.activationPolicy().rawValue)")
        print("[DIAG] panel.level=\(window.level.rawValue) presentationOptions=\(NSApp.presentationOptions.rawValue)")
        print("[DIAG] NSApp.keyWindow=\(NSApp.keyWindow.map { String(describing: type(of: $0)) } ?? "nil")")
        print("[DIAG] panel.isKeyWindow=\(window.isKeyWindow) canBecomeKey=\(window.canBecomeKey)")
        print("[DIAG] firstResponder=\(window.firstResponder.map { String(describing: type(of: $0)) } ?? "nil")")
        print("[DIAG] apps=\(state.apps.count) text='\(state.searchText)'")
        print("[DIAG] pageSize=\(state.pageSize) pageCount=\(state.pageCount) currentPage=\(state.currentPage)")

        let field = findSearchField(in: window.contentView)
        print("[DIAG] NSTextField in hierarchy = \(field != nil)")
        if let field {
            print("[DIAG] field.window=\(field.window != nil) acceptsFirstResponder=\(field.acceptsFirstResponder)")
            print("[DIAG] makeFirstResponder => \(window.makeFirstResponder(field))")
            print("[DIAG] after firstResponder=\(window.firstResponder.map { String(describing: type(of: $0)) } ?? "nil")")
        }
        fflush(stdout)
    }

    /// 端到端自检：合成一个 'a' 键事件投递给 App，看能不能写进 searchText
    func selfTestInput() {
        guard let window = dashboardWindow else { return }
        let before = state.searchText

        let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            characters: "a",
            charactersIgnoringModifiers: "a",
            isARepeat: false,
            keyCode: 0
        )
        if let event { NSApp.sendEvent(event) }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let after = self.state.searchText
            let ok = after == before + "a"
            print("[DIAG] 模拟按键 'a': '\(before)' -> '\(after)'  \(ok ? "✅ 输入链路已打通" : "❌ 输入仍丢失")")
            fflush(stdout)
        }
    }

    private func findSearchField(in view: NSView?) -> NSTextField? {
        guard let view else { return nil }
        if let field = view as? NSTextField { return field }
        for sub in view.subviews {
            if let field = findSearchField(in: sub) { return field }
        }
        return nil
    }

    // MARK: - 窗口构建

    private func makeWindow(screen: NSScreen) -> DashboardPanel {
        let panel = DashboardPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.animationBehavior = .none

        // 高于菜单栏(24)与 Dock(20) 的层级，配合 presentationOptions 彻底盖住全屏
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
        ]

        // 三层原生视图叠加，让全屏遮盖层本身也呈现 Liquid Glass：
        // ① 底层 NSVisualEffectView(.behindWindow)：真正模糊桌面与后方窗口
        // ② 中层 NSGlassEffectView（macOS 26+）：折射上面这层模糊结果，产生液态玻璃光感
        // ③ 顶层 NSHostingView：承载搜索框/图标/文字，透明背景，不受玻璃透镜影响
        // NSGlassEffectView 无 behindWindow API，只能取样同窗口内后方的内容，故必须这样分层。
        let container = NSView(frame: screen.frame)
        container.autoresizingMask = [.width, .height]

        // 遮盖层不透明度：越小越透，能看清 Dashboard 后面的窗口/桌面
        // 苹果通知中心的做法就是「低不透明度模糊底 + 独立液态玻璃卡片」
        let backdropOpacity: CGFloat = 0.40

        let blur = NSVisualEffectView(frame: screen.frame)
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.isEmphasized = true
        blur.alphaValue = backdropOpacity
        blur.autoresizingMask = [.width, .height]
        container.addSubview(blur)

        // RETRO_DASHBOARD_LIQUID_BG=0 可退回纯毛玻璃，方便对比观感
        let liquidBGEnabled = ProcessInfo.processInfo.environment["RETRO_DASHBOARD_LIQUID_BG"] != "0"
        if #available(macOS 26.0, *), liquidBGEnabled {
            let glass = NSGlassEffectView(frame: screen.frame)
            glass.style = .clear
            glass.cornerRadius = 0
            glass.tintColor = NSColor(
                calibratedRed: 0.55, green: 0.82, blue: 0.92, alpha: 1
            ).withAlphaComponent(0.05)
            glass.alphaValue = backdropOpacity
            glass.autoresizingMask = [.width, .height]
            container.addSubview(glass)
        }

        let hosting = NSHostingView(
            rootView: DashboardMainView(state: state)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        )
        hosting.frame = screen.frame
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        container.addSubview(hosting)

        panel.contentView = container

        return panel
    }

    // MARK: - 键盘（↑↓ 选择 / ⏎ 打开 / esc 关闭）

    private func startKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let handled = MainActor.assumeIsolated {
                DashboardController.shared.handleKeyDown(event)
            }
            return handled ? nil : event
        }
    }

    private func stopKeyMonitor() {
        guard let monitor = keyMonitor else { return }
        NSEvent.removeMonitor(monitor)
        keyMonitor = nil
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        guard isVisible else { return false }

        // 带 ⌘/⌥/⌃ 的组合键交还给系统（⌘A、⌘V 等仍可用）
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if mods.contains(.command) || mods.contains(.option) || mods.contains(.control) {
            return false
        }

        switch event.keyCode {
        case 53:  // esc：中文输入法正在组词时不抢，先让输入法取消候选
            if isComposingText() { return false }
            closeDashboard()
            return true
        case 123, 124:  // ← →：搜索框为空时翻页；有内容时留给输入框移动光标
            guard state.searchText.isEmpty else { return false }
            state.movePage(by: event.keyCode == 124 ? 1 : -1)
            return true
        case 125:  // ↓
            state.moveSelection(by: 1)
            return true
        case 126:  // ↑
            state.moveSelection(by: -1)
            return true
        case 36, 76:  // return / enter
            state.launchSelected()
            return true
        default:
            return false
        }
    }

    private func isComposingText() -> Bool {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else {
            return false
        }
        return editor.markedRange().length > 0
    }
}
