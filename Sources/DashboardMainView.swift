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

// MARK: - 主界面：macOS 26 液态玻璃全屏 Dashboard

struct DashboardMainView: View {

    @ObservedObject var state: DashboardState
    @State private var hoveredID: String?

    private let ink = Color(red: 0.96, green: 0.95, blue: 0.90)
    private let aqua = Color(red: 0.55, green: 0.82, blue: 0.92)

    var body: some View {
        GeometryReader { geo in
            let uiScale = uiScale(for: geo.size)
            let metrics = slideMetrics(for: geo.size)
            ZStack {
                // ① 全屏玻璃底由窗口层提供（模糊 + 液态玻璃折射），此处只叠氛围层
                // ② 极淡的暗角与布面纹理
                vintageLighting
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                gridTexture
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                // ③ 点空白处关闭
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { DashboardController.shared.closeDashboard() }

                // ④ 主布局：搜索框 / 底栏各自独立成 Liquid Glass 容器，
                //    与分页区分开，避免滚动内容被拉进同一合成层而叠到搜索框上
                VStack(spacing: 0) {
                    searchBar(scale: uiScale)
                        .padding(.top, topSpacing(for: geo.size.height))
                        .dashboardGlassContainer()
                        .zIndex(2)

                    Spacer(minLength: 12)

                    pagedSlides(geo: geo, metrics: metrics)
                        .zIndex(1)

                    Spacer(minLength: 12)

                    pageIndicator(pageCount: state.pageCount, scale: uiScale)
                        .zIndex(2)

                    Spacer(minLength: 12)

                    // bottomBar(width: metrics.gridWidth, scale: uiScale)
                    //     .padding(.bottom, 20)
                    //     .dashboardGlassContainer()
                    //     .zIndex(2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear { state.pageSize = metrics.pageSize }
                .onChange(of: metrics.pageSize) { _, _ in state.pageSize = metrics.pageSize }

                // ⑤ 左下角 "+"（重新扫描应用）
                VStack {
                    Spacer()
                    HStack {
                        addButton(scale: uiScale)
                        Spacer()
                    }
                    .padding(.leading, 34 * uiScale)
                    .padding(.bottom, 30 * uiScale)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .dashboardGlassContainer()
                .zIndex(3)
            }
        }
        // 展开：略放大 → 正常大小；收起：正常大小 → 略放大（配合窗口 alpha 淡入淡出）
        .scaleEffect(state.isPresented ? 1.0 : 1.06)
        .animation(.easeOut(duration: 0.20), value: state.isPresented)
        .preferredColorScheme(.dark)
        .onAppear { state.loadIfNeeded() }
    }

    // MARK: 氛围层

    private var vintageLighting: some View {
        ZStack {
            LinearGradient(
                colors: [.white.opacity(0.045), Color.clear],
                startPoint: .top,
                endPoint: .init(x: 0.5, y: 0.42)
            )

            RadialGradient(
                colors: [Color.clear, Color.clear, Color.black.opacity(0.12)],
                center: .center,
                startRadius: 180,
                endRadius: 900
            )
        }
    }

    private var gridTexture: some View {
        Canvas { context, size in
            let step: CGFloat = 22
            context.stroke(
                Path { path in
                    var x: CGFloat = 0
                    while x < size.width {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                        x += step
                    }
                    var y: CGFloat = 0
                    while y < size.height {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                        y += step
                    }
                },
                with: .color(.white.opacity(0.012)),
                lineWidth: 0.5
            )
        }
    }

    // MARK: 搜索框：Liquid Glass

    /// 以 1512×982（14" MacBook Pro 默认逻辑分辨率）为 1.0 基准的 UI 缩放系数：
    /// 大屏上搜索框、输入框字号、app 名称、翻页指示器按比例放大
    private func uiScale(for size: CGSize) -> CGFloat {
        min(max(min(size.width / 1512, size.height / 982), 0.85), 2.2)
    }

    /// 顶部留白：按屏高百分比缩放 + 固定 20pt，保证大屏不会贴顶、小屏不会过空
    /// body 与 slideMetrics 共用，避免搜索框下移后网格高度算错
    private func topSpacing(for height: CGFloat) -> CGFloat {
        max(24, height * 0.04) + 20
    }

    private func searchBar(scale: CGFloat) -> some View {
        HStack(spacing: 14 * scale) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20 * scale, weight: .medium))
                .foregroundStyle(ink.opacity(0.6))

            SearchField(text: $state.searchText, placeholder: "搜索应用…", fontSize: 21 * scale)
                .frame(height: 32 * scale)

            if !state.searchText.isEmpty {
                Button {
                    state.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16 * scale))
                        .foregroundStyle(ink.opacity(0.45))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 22 * scale)
        .frame(width: 520 * scale, height: 48 * scale)
        .dashboardGlass(
            cornerRadius: 20 * scale,
            interactive: true,
            tint: aqua.opacity(0.25)
        )
        .shadow(color: .black.opacity(0.25), radius: 20 * scale, y: 10 * scale)
    }

    // MARK: 分页 slide（旧版 macOS Dashboard 的横向翻页）

    private struct SlideMetrics {
        let columns: Int
        let rows: Int
        let pageSize: Int
        let slotWidth: CGFloat      // 单个槽位，6×4 槽位铺满整个网格区域
        let slotHeight: CGFloat
        let tileWidth: CGFloat      // 实际 app 格子，占槽位的 60%（缩小 40%）
        let tileHeight: CGFloat
        let gridWidth: CGFloat
        let slideHeight: CGFloat
        let iconSize: CGFloat
        let uiScale: CGFloat
    }

    /// 固定 7×4 槽位铺满屏幕，app 格子与图标按 tileScale 缩放，留白更接近旧 Dashboard
    private func slideMetrics(for size: CGSize) -> SlideMetrics {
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

    private func pagedSlides(geo: GeometryProxy, metrics: SlideMetrics) -> some View {
        let results = state.results
        let pageSize = metrics.pageSize
        let pages: [[(index: Int, app: AppItem)]] = stride(
            from: 0, to: results.count, by: pageSize
        ).map { start in
            (start..<min(start + pageSize, results.count)).map { (index: $0, app: results[$0]) }
        }

        return Group {
            if pages.isEmpty {
                emptyState(scale: metrics.uiScale)
                    .frame(width: geo.size.width, height: metrics.slideHeight)
                    .contentShape(Rectangle())
                    .onTapGesture { DashboardController.shared.closeDashboard() }
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(Array(pages.enumerated()), id: \.offset) { pageIndex, items in
                            // alignment: .top = 每页内容顶部对齐（flex-start），
                            // 最后一页不足整页时从第一行开始排，而不是垂直居中
                            slideView(items: items, metrics: metrics)
                                .frame(width: geo.size.width, height: metrics.slideHeight, alignment: .top)
                                .id(pageIndex)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: Binding(
                    get: { Optional(state.currentPage) },
                    set: { state.currentPage = $0 ?? 0 }
                ))
                .scrollIndicators(.hidden)
                .frame(width: geo.size.width, height: metrics.slideHeight)
                .clipShape(Rectangle())
                // 点击分页区里 app 之外的空白处退出（旧版 Dashboard 的行为）；
                // app 格子与圆点/箭头按钮有自己的手势，优先级更高，不会误关
                .contentShape(Rectangle())
                .onTapGesture { DashboardController.shared.closeDashboard() }
                .onChange(of: state.currentPage) { _, page in
                    let first = page * pageSize
                    if first < results.count, state.selectedIndex / pageSize != page {
                        state.selectedIndex = first
                    }
                }
            }
        }
    }

    private func slideView(
        items: [(index: Int, app: AppItem)],
        metrics: SlideMetrics
    ) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.fixed(metrics.slotWidth), spacing: 0),
                count: metrics.columns
            ),
            spacing: 0
        ) {
            ForEach(items, id: \.app.id) { item in
                AppTile(
                    app: item.app,
                    ink: ink,
                    aqua: aqua,
                    tileSize: CGSize(width: metrics.tileWidth, height: metrics.tileHeight),
                    iconSize: metrics.iconSize,
                    uiScale: metrics.uiScale,
                    isSelected: item.index == state.selectedIndex,
                    isHovered: hoveredID == item.app.id
                )
                // 固定尺寸的 hover 命中区：不随内部 scaleEffect / 玻璃层变化，避免时灵时不灵
                .frame(width: metrics.tileWidth, height: metrics.tileHeight)
                .contentShape(RoundedRectangle(cornerRadius: 20 * metrics.uiScale, style: .continuous))
                .onHover { inside in
                    if inside {
                        hoveredID = item.app.id
                    } else if hoveredID == item.app.id {
                        hoveredID = nil
                    }
                }
                .onTapGesture { state.launch(item.app) }
                .frame(width: metrics.slotWidth, height: metrics.slotHeight)
            }
        }
    }

    /// 旧版 Dashboard 的页码圆点 + 左右箭头
    private func pageIndicator(pageCount: Int, scale: CGFloat) -> some View {
        Group {
            if !state.results.isEmpty {
                HStack(spacing: 16 * scale) {
                    Button { state.movePage(by: -1) } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16 * scale, weight: .medium))
                            .foregroundStyle(ink.opacity(state.currentPage > 0 ? 0.7 : 0.2))
                            .frame(width: 34 * scale, height: 34 * scale)
                    }
                    .buttonStyle(.plain)
                    .disabled(state.currentPage <= 0)

                    HStack(spacing: 6 * scale) {
                        ForEach(0..<pageCount, id: \.self) { page in
                            Button { state.currentPage = page } label: {
                                Circle()
                                    .fill(page == state.currentPage ? ink : ink.opacity(0.28))
                                    .frame(
                                        width: (page == state.currentPage ? 10 : 7.5) * scale,
                                        height: (page == state.currentPage ? 10 : 7.5) * scale
                                    )
                                    .frame(width: 20 * scale, height: 26 * scale)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("第 \(page + 1) 页")
                        }
                    }

                    Button { state.movePage(by: 1) } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 16 * scale, weight: .medium))
                            .foregroundStyle(ink.opacity(state.currentPage < pageCount - 1 ? 0.7 : 0.2))
                            .frame(width: 34 * scale, height: 34 * scale)
                    }
                    .buttonStyle(.plain)
                    .disabled(state.currentPage >= pageCount - 1)

                    Text("\(min(state.currentPage + 1, pageCount)) / \(pageCount)")
                        .font(.system(size: 12 * scale, design: .monospaced))
                        .foregroundStyle(ink.opacity(0.42))
                        .frame(minWidth: 48 * scale, alignment: .leading)
                }
                .frame(height: 36 * scale)
            }
        }
    }

    private func emptyState(scale: CGFloat) -> some View {
        VStack(spacing: 12 * scale) {
            Image(systemName: state.isLoading ? "clock.arrow.circlepath" : "magnifyingglass")
                .font(.system(size: 32 * scale, weight: .light))
                .foregroundStyle(ink.opacity(0.25))
            Text(state.isLoading ? "正在索引应用…" : "没有找到匹配的应用")
                .font(.system(size: 14 * scale, design: .monospaced))
                .foregroundStyle(ink.opacity(0.45))
        }
        .frame(maxWidth: .infinity, minHeight: 220)
    }

    // MARK: 底部状态栏：Liquid Glass

    private func bottomBar(width: CGFloat, scale: CGFloat) -> some View {
        HStack(spacing: 18 * scale) {
            Text("⌥ SPACE")
                .foregroundStyle(aqua.opacity(0.65))

            Rectangle()
                .fill(ink.opacity(0.16))
                .frame(width: 1, height: 12)

            Text("\(state.results.count) WIDGETS")
                .foregroundStyle(ink.opacity(0.45))

            Spacer()

            Text("←→ SLIDE")
                .foregroundStyle(ink.opacity(0.40))
            Text("↑↓ SELECT")
                .foregroundStyle(ink.opacity(0.40))
            Text("⏎ OPEN")
                .foregroundStyle(ink.opacity(0.40))
            Text("ESC CLOSE")
                .foregroundStyle(ink.opacity(0.40))
        }
        .font(.system(size: 11 * scale, weight: .medium, design: .monospaced))
        .padding(.horizontal, 22 * scale)
        .frame(width: width, height: 36 * scale)
        .dashboardGlass(cornerRadius: 14 * scale)
    }

    // MARK: 左下角 "+"：Liquid Glass 圆形按钮

    private func addButton(scale: CGFloat) -> some View {
        Button {
            state.reload()
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(.white.opacity(0.24), lineWidth: 1)
                Text("+")
                    .font(.system(size: 24 * scale, weight: .light))
                    .foregroundStyle(ink.opacity(0.9))
            }
            .frame(width: 44 * scale, height: 44 * scale)
            .dashboardCircleGlass()
        }
        .buttonStyle(.plain)
        .help("重新扫描已安装的应用")
    }
}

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
            tint: aqua.opacity(0.18)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20 * uiScale, style: .continuous))
        .scaleEffect(isHovered ? 1.04 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isHovered)
    }
}
