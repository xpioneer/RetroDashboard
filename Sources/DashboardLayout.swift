import SwiftUI

// MARK: - 布局尺寸计算（调大小 / 列数 / 边距集中在这里）

extension DashboardMainView {

    /// 以 1512×982（14" MacBook Pro 默认逻辑分辨率）为 1.0 基准的 UI 缩放系数：
    /// 大屏上搜索框、输入框字号、app 名称、翻页指示器按比例放大
    func uiScale(for size: CGSize) -> CGFloat {
        min(max(min(size.width / 1512, size.height / 982), 0.85), 2.2)
    }

    /// 顶部留白：按屏高百分比缩放 + 固定 20pt，保证大屏不会贴顶、小屏不会过空
    /// body 与 slideMetrics 共用，避免搜索框下移后网格高度算错
    func topSpacing(for height: CGFloat) -> CGFloat {
        max(24, height * 0.04) + 20
    }

    struct SlideMetrics {
        let columns: Int
        let rows: Int
        let pageSize: Int
        let slotWidth: CGFloat      // 单个槽位
        let slotHeight: CGFloat
        let tileWidth: CGFloat      // 实际 app 格子
        let tileHeight: CGFloat
        let gridWidth: CGFloat
        let slideHeight: CGFloat
        let iconSize: CGFloat
        let uiScale: CGFloat
    }

    /// 固定 7×4 槽位铺满屏幕，app 格子与图标按 tileScale 缩放，留白更接近旧 Dashboard
    func slideMetrics(for size: CGSize) -> SlideMetrics {
        let columns = 7
        let rows = 4
        let tileScale: CGFloat = 0.8
        let sideMargin: CGFloat = 20
        let gridWidth = max(320, size.width - sideMargin * 2)
        let uiScale = uiScale(for: size)

        let topInset = topSpacing(for: size.height) + 60 * uiScale   // 搜索框顶部留白 + 搜索框高度
        let bottomInset: CGFloat = 36 * uiScale + 36 + 20 + 52        // 圆点 + 底栏 + 底部留白 + 三个 Spacer
        let slideHeight = max(280, size.height - topInset - bottomInset)

        let slotWidth = gridWidth / CGFloat(columns)
        let slotHeight = slideHeight / CGFloat(rows)
        let tileWidth = slotWidth * tileScale
        let tileHeight = tileWidth //old: slotHeight * tileScale
        let iconSize = max(48, min(tileHeight - 34 * uiScale, tileWidth * 0.66))

        return SlideMetrics(
            columns: columns,
            rows: rows,
            pageSize: columns * rows,
            slotWidth: slotWidth,
            slotHeight: slotHeight,
            tileWidth: tileWidth,
            tileHeight: tileHeight,
            gridWidth: gridWidth,
            slideHeight: slideHeight,
            iconSize: iconSize,
            uiScale: uiScale
        )
    }
}
