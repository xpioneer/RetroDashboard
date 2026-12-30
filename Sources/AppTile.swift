import SwiftUI

// MARK: - 单个 Liquid Glass widget

struct AppTile: View {

    let app: AppItem
    let ink: Color
    let aqua: Color
    let tileSize: CGSize
    let iconSize: CGFloat
    let uiScale: CGFloat
    let isSelected: Bool
    let isHovered: Bool

    var body: some View {
        VStack(spacing: 10 * uiScale) {
            Image(nsImage: app.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: iconSize, height: iconSize)
                .shadow(color: .black.opacity(0.35), radius: 8 * uiScale, y: 5 * uiScale)

            Text(app.name)
                .font(.system(size: 13 * uiScale, weight: .medium))
                .foregroundStyle(ink.opacity(isSelected || isHovered ? 1.0 : 0.84))
                .lineLimit(1)
                .truncationMode(.middle)
                .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
        }
        .frame(width: tileSize.width, height: tileSize.height)
        .dashboardTileGlass(
            cornerRadius: 20 * uiScale,
            active: isHovered,
            // tint: aqua.opacity(0.18)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20 * uiScale, style: .continuous))
        .scaleEffect(isHovered ? 1.04 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isHovered)
    }
}
