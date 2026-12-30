import AppKit
import SwiftUI

// MARK: - Liquid Glass 兼容封装（macOS 26+ 用液态玻璃，旧系统回退到普通玻璃）
// 全屏背景底（behindWindow 模糊 + NSGlassEffectView 液态玻璃折射）在
// DashboardController.makeWindow 里作为原生层叠加在 NSHostingView 之下。

@available(macOS 26.0, *)
private func liquidGlassStyle(interactive: Bool, tint: Color?) -> Glass {
    var style = interactive ? Glass.regular.interactive() : Glass.regular
    if let tint { style = style.tint(tint) }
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
                .overlay(
                    shape.strokeBorder(
                        .white.opacity(selected ? 0.38 : 0.0),
                        lineWidth: 1
                    )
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
            self.glassEffect(.regular.interactive(), in: Circle())
        } else {
            self.background(Circle().fill(.white.opacity(0.10)))
                .overlay(Circle().strokeBorder(.white.opacity(0.24), lineWidth: 1))
        }
    }

    /// 平时完全透明、无边框；只有悬浮时才浮出液态玻璃。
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
            let style: Glass = active ? liquidGlassStyle(interactive: true, tint: tint) : .identity
            self.glassEffect(style, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(active ? 0.28 : 0), lineWidth: 1))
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
