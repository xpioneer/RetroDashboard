import AppKit
import SwiftUI

// MARK: - 主界面：macOS 26 液态玻璃全屏 Dashboard
// 玻璃材质封装见 GlassModifiers.swift；尺寸计算见 DashboardLayout.swift

struct DashboardMainView: View {

    @ObservedObject var state: DashboardState
    @State private var hoveredID: String?
    /// 所有可点击元素的悬停集合：非空时显示手型指针，空时恢复箭头
    @State private var hoveredTargets: Set<String> = []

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

                // gridTexture
                //     .ignoresSafeArea()
                //     .allowsHitTesting(false)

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
        // 鼠标落在 app / 可点击按钮上 → 手型指针；离开或格子被搜索过滤掉 → 恢复箭头
        .onChange(of: hoveredTargets) { _, targets in
            if targets.isEmpty {
                NSCursor.arrow.set()
            } else {
                NSCursor.pointingHand.set()
            }
        }
    }

    // MARK: 氛围层

    private var vintageLighting: some View {
        ZStack {
            // 极淡氛围：提亮与暗角都很轻，避免压掉壁纸色彩，给玻璃折射留层次
            Color.white.opacity(0.03)

            LinearGradient(
                colors: [.white.opacity(0.06), Color.clear],
                startPoint: .top,
                endPoint: .init(x: 0.5, y: 0.55)
            )

            RadialGradient(
                colors: [Color.clear, Color.clear, Color.black.opacity(0.04)],
                center: .center,
                startRadius: 320,
                endRadius: 1000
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
                .modifier(HandCursor(id: "search-clear", targets: $hoveredTargets))
            }
        }
        .padding(.horizontal, 22 * scale)
        .frame(width: 520 * scale, height: 48 * scale)
        .dashboardGlass(
            cornerRadius: 20 * scale,
            interactive: true,
            // tint: aqua.opacity(0.25)
        )
        // 重黑影会把玻璃压暗，改轻一点，让高光边和折射显出来
        .shadow(color: .black.opacity(0.10), radius: 16 * scale, y: 6 * scale)
    }

    // MARK: 分页 slide（旧版 macOS Dashboard 的横向翻页）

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
                ScrollViewReader { proxy in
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
                        // 点圆点/箭头时，用 easeInOut 平滑滚动到目标页（旧版翻页的丝滑感）
                        withAnimation(.easeInOut(duration: 0.32)) {
                            proxy.scrollTo(page, anchor: .leading)
                        }
                        let first = page * pageSize
                        if first < results.count, state.selectedIndex / pageSize != page {
                            state.selectedIndex = first
                        }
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
                    let target = "tile:\(item.app.id)"
                    if inside {
                        hoveredID = item.app.id
                        hoveredTargets.insert(target)
                    } else {
                        if hoveredID == item.app.id { hoveredID = nil }
                        hoveredTargets.remove(target)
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
                    .modifier(HandCursor(id: "page-prev", targets: $hoveredTargets))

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
                            .modifier(HandCursor(id: "page-dot:\(page)", targets: $hoveredTargets))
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
                    .modifier(HandCursor(id: "page-next", targets: $hoveredTargets))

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
        .modifier(HandCursor(id: "add-button", targets: $hoveredTargets))
    }
}

// MARK: - 手型指针（统一由 hoveredTargets 驱动，避免多个控件交错切换时闪烁）

private struct HandCursor: ViewModifier {
    let id: String
    @Binding var targets: Set<String>

    func body(content: Content) -> some View {
        content.onHover { inside in
            if inside {
                targets.insert(id)
            } else {
                targets.remove(id)
            }
        }
    }
}
