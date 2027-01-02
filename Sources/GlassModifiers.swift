import AppKit
import SwiftUI

// MARK: - Liquid Glass 兼容封装（macOS 26+ 用液态玻璃，旧系统回退到普通玻璃）
// 全屏背景底（behindWindow 模糊 + NSGlassEffectView 液态玻璃折射）在
// DashboardController.makeWindow 里作为原生层叠加在 NSHostingView 之下。

@available(macOS 26.0, *)
private func liquidGlassStyle(interactive: Bool, tint: Color?) -> Glass {
    // 关键：Glass.regular 在深色外观下自带暗底，加上本 App 背景层是低不透明度的
    // NSVisualEffectView(.behindWindow)，玻璃没有可折射的亮色内容，就会渲染成黑块。
    // Glass.clear 不带暗底，只保留折射与高光，更接近通知中心里那种清透玻璃。
    var style = interactive ? Glass.clear.interactive() : Glass.clear
    style = style.tint(tint ?? .white.opacity(0.18))
    return style
}

extension View {

    /// 把当前视图包成液态玻璃；旧系统回退到半透明底 + 描边
    @ViewBuilder
    func dashboardGlass(
        cornerRadius: CGFloat,
        interactive: Bool = false,
        tint: Color? = nil,
        selected: Bool = false
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            self.glassEffect(
                liquidGlassStyle(interactive: interactive, tint: tint),
                in: shape
            )
                // 通知中心式玻璃表面：顶部渐亮 + 1px 高光边。
                // 用固定结构的 overlay（只改 opacity），不触发玻璃层重建。
                .overlay(
                    ZStack {
                        shape.fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(selected ? 0.24 : 0.15),
                                    Color.white.opacity(selected ? 0.08 : 0.04),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        shape.strokeBorder(
                            .white.opacity(selected ? 0.50 : 0.34),
                            lineWidth: 1
                        )
                    }
                )
        } else {
            self.background(
                shape.fill(.white.opacity(selected ? 0.17 : 0.10))
            )
            .overlay(
                shape.strokeBorder(
                    .white.opacity(selected ? 0.32 : 0.14),
                    lineWidth: 1
                )
            )
        }
    }

    /// 圆形液态玻璃按钮
    @ViewBuilder
    func dashboardCircleGlass() -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(liquidGlassStyle(interactive: true, tint: nil), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.34), lineWidth: 1))
        } else {
            self.background(Circle().fill(.white.opacity(0.10)))
                .overlay(Circle().strokeBorder(.white.opacity(0.24), lineWidth: 1))
        }
    }

    /// 平时完全透明、无边框；只有悬浮时才浮出与搜索框同款的液态玻璃。
    /// 关键：视图结构始终不变，用 Glass.identity 关闭效果而不是用 if 分支增删视图，
    /// 否则每次 hover 都会重建 AppKit 玻璃层 / tracking area，导致 hover 时灵时不灵。
    @ViewBuilder
    func dashboardTileGlass(
        cornerRadius: CGFloat,
        active: Bool,
        tint: Color? = nil
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            // 与搜索框 dashboardGlass 同款：中性白 tint + 顶部渐亮 + 白色亮边，
            // 悬浮时用更强的渐变/描边，让玻璃浮出得更润、更通透
            let style: Glass = active ? liquidGlassStyle(interactive: true, tint: tint) : .identity
            self.glassEffect(style, in: shape)
                .overlay(
                    ZStack {
                        shape.fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(active ? 0.28 : 0),
                                    Color.white.opacity(active ? 0.10 : 0),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        shape.strokeBorder(
                            .white.opacity(active ? 0.55 : 0),
                            lineWidth: 1.2
                        )
                    }
                )
        } else {
            self.background(shape.fill(.regularMaterial).opacity(active ? 1 : 0))
                .overlay(shape.strokeBorder(.white.opacity(active ? 0.28 : 0), lineWidth: 1))
        }
    }

    /// macOS 26 的 GlassEffectContainer：让相邻玻璃元素产生光学折射/融合
    @ViewBuilder
    func dashboardGlassContainer(spacing: CGFloat = 16) -> some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { self }
        } else {
            self
        }
    }
}
