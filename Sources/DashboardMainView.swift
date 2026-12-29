import AppKit
import SwiftUI

// MARK: - 全屏 behindWindow 玻璃底
// macOS 26 的 NSGlassEffectView 只能折射"窗口内部"的内容，
// 要模糊窗口后面的桌面/其他 App，仍必须用 NSVisualEffectView(.behindWindow)。
// 这一层负责底，上面的控件在 macOS 26 下全部用真正的 Liquid Glass。

struct GlassView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView(frame: .zero)
        view.material = material
        view.blendingMode = blending
        view.state = .active
        view.isEmphasized = true
        view.autoresizingMask = [.width, .height]
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
    }
}

// MARK: - Liquid Glass 兼容封装（macOS 26+ 用液态玻璃，旧系统回退到普通玻璃）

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

    /// 滚动区内的格子材质：严格留在 ScrollView 的裁剪区域内。
    /// macOS 26 的 .glassEffect 走窗口级合成，会绕过 ScrollView 裁剪浮到搜索框上，
    /// 所以格子改用 SwiftUI Material（普通 NSVisualEffectView），搜索框等固定控件才用 Liquid Glass。
    @ViewBuilder
    func dashboardTileGlass(
        cornerRadius: CGFloat,
        selected: Bool = false,
        tint: Color? = nil
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        self.background(shape.fill(.regularMaterial))
            .overlay {
                if let tint, selected {
                    shape.fill(tint.opacity(0.18))
                }
            }
            .overlay(
                shape.strokeBorder(
                    .white.opacity(selected ? 0.38 : 0.14),
                    lineWidth: 1
                )
            )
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
            let metrics = slideMetrics(for: geo.size)
            ZStack {
                // ① 全屏毛玻璃底（模糊桌面，不铺实心底色）
                GlassView()
                    .ignoresSafeArea()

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
                    searchBar
                        .padding(.top, max(48, geo.size.height * 0.09))
                        .dashboardGlassContainer()
                        .zIndex(2)

                    Spacer(minLength: 24)

                    pagedSlides(geo: geo, metrics: metrics)
                        .zIndex(1)

                    Spacer(minLength: 16)

                    pageIndicator(pageCount: state.pageCount)
                        .zIndex(2)

                    Spacer(minLength: 16)

                    bottomBar
                        .padding(.bottom, 34)
                        .dashboardGlassContainer()
                        .zIndex(2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear { state.pageSize = metrics.pageSize }
                .onChange(of: metrics.pageSize) { _, _ in state.pageSize = metrics.pageSize }

                // ⑤ 左下角 "+"（重新扫描应用）
                VStack {
                    Spacer()
                    HStack {
                        addButton
                        Spacer()
                    }
                    .padding(.leading, 34)
                    .padding(.bottom, 30)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .dashboardGlassContainer()
                .zIndex(3)
            }
        }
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

    private var searchBar: some View {
        HStack(spacing: 14) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(ink.opacity(0.6))

            SearchField(text: $state.searchText, placeholder: "搜索应用…")
                .frame(height: 32)

            if !state.searchText.isEmpty {
                Button {
                    state.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(ink.opacity(0.45))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 22)
        .frame(width: 540, height: 60)
        .dashboardGlass(cornerRadius: 20, interactive: true, tint: aqua.opacity(0.25))
        .shadow(color: .black.opacity(0.25), radius: 20, y: 10)
    }

    // MARK: 分页 slide（旧版 macOS Dashboard 的横向翻页）

    private struct SlideMetrics {
        let columns: Int
        let pageSize: Int
        let slideHeight: CGFloat
    }

    private func slideMetrics(for size: CGSize) -> SlideMetrics {
        let tileW: CGFloat = 140
        let tileH: CGFloat = 138
        let gap: CGFloat = 24
        let maxWidth = min(size.width - 120, 1220)
        let columns = max(3, min(5, Int((maxWidth + gap) / (tileW + gap))))
        let availableHeight = max(240, size.height - 380)
        let rows = max(2, min(3, Int((availableHeight + gap) / (tileH + gap))))
        let height = CGFloat(rows) * tileH + CGFloat(rows - 1) * gap + 24
        return SlideMetrics(columns: columns, pageSize: columns * rows, slideHeight: height)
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
                emptyState
                    .frame(width: geo.size.width, height: metrics.slideHeight)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(Array(pages.enumerated()), id: \.offset) { pageIndex, items in
                            slideView(items: items, metrics: metrics)
                                .frame(width: geo.size.width, height: metrics.slideHeight)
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
            columns: Array(repeating: GridItem(.fixed(140), spacing: 24), count: metrics.columns),
            spacing: 24
        ) {
            ForEach(items, id: \.app.id) { item in
                AppTile(
                    app: item.app,
                    ink: ink,
                    aqua: aqua,
                    isSelected: item.index == state.selectedIndex,
                    isHovered: hoveredID == item.app.id
                )
                .onHover { inside in
                    if inside {
                        hoveredID = item.app.id
                    } else if hoveredID == item.app.id {
                        hoveredID = nil
                    }
                }
                .onTapGesture { state.launch(item.app) }
            }
        }
    }

    /// 旧版 Dashboard 的页码圆点 + 左右箭头
    private func pageIndicator(pageCount: Int) -> some View {
        Group {
            if !state.results.isEmpty {
                HStack(spacing: 12) {
                    Button { state.movePage(by: -1) } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(ink.opacity(state.currentPage > 0 ? 0.7 : 0.2))
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .disabled(state.currentPage <= 0)

                    HStack(spacing: 4) {
                        ForEach(0..<pageCount, id: \.self) { page in
                            Button { state.currentPage = page } label: {
                                Circle()
                                    .fill(page == state.currentPage ? ink : ink.opacity(0.28))
                                    .frame(
                                        width: page == state.currentPage ? 8 : 6,
                                        height: page == state.currentPage ? 8 : 6
                                    )
                                    .frame(width: 16, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("第 \(page + 1) 页")
                        }
                    }

                    Button { state.movePage(by: 1) } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(ink.opacity(state.currentPage < pageCount - 1 ? 0.7 : 0.2))
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .disabled(state.currentPage >= pageCount - 1)

                    Text("\(min(state.currentPage + 1, pageCount)) / \(pageCount)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(ink.opacity(0.42))
                        .frame(minWidth: 42, alignment: .leading)
                }
                .frame(height: 28)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: state.isLoading ? "clock.arrow.circlepath" : "magnifyingglass")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(ink.opacity(0.25))
            Text(state.isLoading ? "正在索引应用…" : "没有找到匹配的应用")
                .font(.system(size: 14, design: .monospaced))
                .foregroundStyle(ink.opacity(0.45))
        }
        .frame(maxWidth: .infinity, minHeight: 220)
    }

    // MARK: 底部状态栏：Liquid Glass

    private var bottomBar: some View {
        HStack(spacing: 18) {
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
        .font(.system(size: 11, weight: .medium, design: .monospaced))
        .padding(.horizontal, 22)
        .frame(width: 1220, height: 36)
        .dashboardGlass(cornerRadius: 14)
    }

    // MARK: 左下角 "+"：Liquid Glass 圆形按钮

    private var addButton: some View {
        Button {
            state.reload()
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(.white.opacity(0.24), lineWidth: 1)
                Text("+")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(ink.opacity(0.9))
            }
            .frame(width: 44, height: 44)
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
    let isSelected: Bool
    let isHovered: Bool

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: app.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 88, height: 88)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 5)

            Text(app.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(ink.opacity(isSelected || isHovered ? 1.0 : 0.84))
                .lineLimit(1)
                .truncationMode(.middle)
                .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
        }
        .frame(width: 140, height: 138)
        .dashboardTileGlass(
            cornerRadius: 18,
            selected: isSelected,
            tint: aqua
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .scaleEffect(isHovered ? 1.04 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isHovered)
    }
}
