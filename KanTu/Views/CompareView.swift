import SwiftUI
import CoreGraphics
import AppKit

/// 比较模式两侧画布的实时同步器。直接在 NSView 层同步，避免只靠 SwiftUI 绑定转发造成一先一后。
private final class CompareCanvasSync {
    weak var left: InteractiveImageNSView?
    weak var right: InteractiveImageNSView?
    var enabled = true
    var onZoomChanged: ((CGFloat, CompareSide) -> Void)?
    var onPanChanged: ((CGPoint, CompareSide) -> Void)?
    private var applying = false

    func attach(_ view: InteractiveImageNSView, side: CompareSide) {
        switch side {
        case .left: left = view
        case .right: right = view
        }
        guard enabled else { return }
        if let zoom = left?.zoomScale ?? right?.zoomScale {
            applyZoom(zoom, from: side)
        }
        if let pan = left?.currentPanOffset ?? right?.currentPanOffset {
            applyPan(pan, from: side)
        }
    }

    func detach(_ view: InteractiveImageNSView, side: CompareSide) {
        switch side {
        case .left: if left === view { left = nil }
        case .right: if right === view { right = nil }
        }
    }

    /// 同步开启时两侧一起设定；关闭时只写回发起手势的那一侧，避免另一侧被旧绑定值覆盖。
    func applyZoom(_ value: CGFloat, from side: CompareSide) {
        guard !applying else { return }
        applying = true
        defer { applying = false }
        if enabled {
            left?.setZoomScale(value)
            right?.setZoomScale(value)
        }
        onZoomChanged?(value, side)
    }

    func applyPan(_ value: CGPoint, from side: CompareSide) {
        guard !applying else { return }
        applying = true
        defer { applying = false }
        if enabled {
            left?.setPanOffset(value)
            right?.setPanOffset(value)
        }
        onPanChanged?(value, side)
    }
}

/// 卷帘分割线的透明拖拽区。用 AppKit 鼠标事件绕过 NSView 图片画布对 SwiftUI 手势的命中竞争。
private struct SplitDividerControl: NSViewRepresentable {
    let onDrag: (CGFloat) -> Void
    let onDragStart: () -> Void
    let onDragEnd: () -> Void

    func makeNSView(context: Context) -> SplitDividerNSView {
        let view = SplitDividerNSView()
        view.onDrag = onDrag
        view.onDragStart = onDragStart
        view.onDragEnd = onDragEnd
        return view
    }

    func updateNSView(_ view: SplitDividerNSView, context: Context) {
        view.onDrag = onDrag
        view.onDragStart = onDragStart
        view.onDragEnd = onDragEnd
    }
}

private final class SplitDividerNSView: NSView {
    var onDrag: ((CGFloat) -> Void)?
    var onDragStart: (() -> Void)?
    var onDragEnd: (() -> Void)?
    private var lastWindowX: CGFloat?
    private var isDragging = false

    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    override func mouseDown(with event: NSEvent) {
        guard !isDragging else { return }
        isDragging = true
        lastWindowX = event.locationInWindow.x
        onDragStart?()
        window?.isMovableByWindowBackground = false
        window?.makeFirstResponder(self)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        let x = event.locationInWindow.x
        defer { lastWindowX = x }
        guard let lastWindowX else { return }
        // 每次只回传相对上次事件的增量，避免与已更新的 splitPosition 重复累加。
        onDrag?(x - lastWindowX)
    }

    override func mouseUp(with event: NSEvent) {
        finishDrag()
    }

    private func finishDrag() {
        guard isDragging else { return }
        isDragging = false
        lastWindowX = nil
        onDragEnd?()
    }

    deinit {
        if isDragging { onDragEnd?() }
    }
}

struct CompareView: View {
    @ObservedObject var model: AppModel
    @AppStorage(CanvasBackgroundSettings.key) private var canvasBackground: CanvasBackgroundMode = CanvasBackgroundSettings.defaultValue
    @State private var canvasSync = CompareCanvasSync()

    private var leftZoom: Binding<CGFloat> {
        model.syncCompareZoom ? $model.compareZoomScale : $model.compareLeftZoomScale
    }

    private var rightZoom: Binding<CGFloat> {
        model.syncCompareZoom ? $model.compareZoomScale : $model.compareRightZoomScale
    }

    private var leftPan: Binding<CGPoint> {
        model.syncCompareZoom ? $model.comparePanOffset : $model.compareLeftPanOffset
    }

    private var rightPan: Binding<CGPoint> {
        model.syncCompareZoom ? $model.comparePanOffset : $model.compareRightPanOffset
    }

    var body: some View {
        ZStack {
            CanvasBackgroundView(mode: canvasBackground)
                .ignoresSafeArea()

            Group {
                if model.compareLayout == .sideBySide {
                    HStack(spacing: 1) {
                        comparePane(
                            title: "A",
                            item: model.compareLeftItem,
                            otherItem: model.compareRightItem,
                            side: .left,
                            zoom: leftZoom,
                            pan: leftPan,
                            sync: canvasSync
                        )
                        comparePane(
                            title: "B",
                            item: model.compareRightItem,
                            otherItem: model.compareLeftItem,
                            side: .right,
                            zoom: rightZoom,
                            pan: rightPan,
                            sync: canvasSync
                        )
                    }
                } else {
                    SplitCompareView(
                        model: model,
                        background: $canvasBackground,
                        sync: canvasSync
                    )
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 94)
            .padding(.bottom, 20)
        }
        .onAppear {
            canvasSync.enabled = model.syncCompareZoom
            canvasSync.onZoomChanged = { value, side in model.setCompareZoomScale(value, side: side) }
            canvasSync.onPanChanged = { value, side in model.setComparePan(value, side: side) }
        }
        .onChange(of: model.syncCompareZoom) { _, enabled in
            canvasSync.enabled = enabled
        }
    }

    @ViewBuilder
    private func comparePane(
        title: String,
        item: ImageItem?,
        otherItem: ImageItem?,
        side: CompareSide,
        zoom: Binding<CGFloat>,
        pan: Binding<CGPoint>,
        sync: CompareCanvasSync
    ) -> some View {
        let isActive = model.compareActiveSide == side

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(isActive ? Color.black.opacity(0.82) : Color.white.opacity(0.55))
                    .frame(width: 22, height: 18)
                    .background(
                        isActive
                            ? Color(red: 0.65, green: 0.82, blue: 0.75)
                            : Color.white.opacity(0.08),
                        in: Capsule()
                    )
                    .help(isActive ? "方向键正在切换这一侧" : "在工具栏选择 A/B 后可用方向键切换")

                Menu {
                    ForEach(model.images.indices, id: \.self) { imageIndex in
                        let image = model.images[imageIndex]
                        Button(image.name) {
                            if side == .left { model.setCompareLeft(imageIndex) }
                            else { model.setCompareRight(imageIndex) }
                        }
                    }
                    Divider()
                    Button("选择其他图片…") {
                        model.chooseExternalCompareImage(for: side)
                    }
                    if (side == .left ? model.compareLeftExternal : model.compareRightExternal) != nil {
                        Button("移除此侧外部图片") {
                            model.clearCompareExternal(side: side)
                        }
                    }
                } label: {
                    Text(item?.name ?? "选择图片")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }
                .menuStyle(.borderlessButton)

                Spacer()
            }
            .padding(.horizontal, 13)
            .frame(height: 40)
            .background {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Rectangle().fill(Color.black.opacity(0.52))
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 1)
            }
            .zIndex(1)

            ZStack {
                CanvasBackgroundView(mode: canvasBackground)
                if let item {
                    CompareImageCanvas(
                        item: item,
                        otherItem: otherItem,
                        side: side,
                        syncZoom: model.syncCompareZoom,
                        zoomScale: zoom,
                        panOffset: pan,
                        sync: sync,
                        onBaseScaleChange: { model.setCompareBaseScale($0, side: $1) },
                        onDoubleClickZoom: { target in model.setCanvasZoom(target, side: side) }
                    )
                    .padding(8)
                } else {
                    ContentUnavailableView("没有可比较的图片", systemImage: "rectangle.split.2x1")
                }
            }
            .contextMenu {
                if let item {
                    ImageContextMenu(model: model, item: item)
                }
                if item != nil {
                    Divider()
                }
                CanvasBackgroundMenu(selection: $canvasBackground)
            }

            HStack {
                if let item {
                    Text("\(item.fileExtension)  ·  \(item.fileSizeText)")
                }
                Spacer()
                Text(model.syncCompareZoom ? "同倍率 · 缩放/平移已同步" : "独立查看")
            }
            .font(.system(size: 10))
            .foregroundStyle(.white.opacity(0.48))
            .padding(.horizontal, 13)
            .frame(height: 31)
            .background {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Rectangle().fill(Color.black.opacity(0.42))
                }
            }
            .zIndex(1)
        }
        .background(Color.black.opacity(0.20))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.setCompareExternal(url, side: side)
            return true
        }
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(
                    isActive ? Color(red: 0.65, green: 0.82, blue: 0.75).opacity(0.75) : Color.white.opacity(0.08),
                    lineWidth: isActive ? 1.5 : 1
                )
        }
    }
}

private struct SplitCompareView: View {
    @ObservedObject var model: AppModel
    @Binding var background: CanvasBackgroundMode
    let sync: CompareCanvasSync
    @State private var splitPosition: CGFloat = 0.5

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            let height = max(geometry.size.height, 1)
            let leftItem = model.compareLeftItem
            let rightItem = model.compareRightItem
            let usableRange = dividerRange(width: width, height: height, leftItem: leftItem, rightItem: rightItem)
            let splitX = min(max(width * splitPosition, usableRange.lowerBound), usableRange.upperBound)

            ZStack {
                CanvasBackgroundView(mode: background)

                if let leftItem {
                    CompareImageCanvas(
                        item: leftItem,
                        otherItem: rightItem,
                        side: .left,
                        syncZoom: true,
                        zoomScale: $model.compareZoomScale,
                        panOffset: $model.comparePanOffset,
                        sync: sync,
                        onBaseScaleChange: { model.setCompareBaseScale($0, side: $1) },
                        onDoubleClickZoom: { target in model.setCanvasZoom(target, side: .left) }
                    )
                    .frame(width: width, height: height)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: splitX)
                    }
                }

                if let rightItem {
                    CompareImageCanvas(
                        item: rightItem,
                        otherItem: leftItem,
                        side: .right,
                        syncZoom: true,
                        zoomScale: $model.compareZoomScale,
                        panOffset: $model.comparePanOffset,
                        sync: sync,
                        onBaseScaleChange: { model.setCompareBaseScale($0, side: $1) },
                        onDoubleClickZoom: { target in model.setCanvasZoom(target, side: .right) }
                    )
                    .frame(width: width, height: height)
                    .mask(alignment: .trailing) {
                        Rectangle().frame(width: width - splitX)
                    }
                }

                HStack(alignment: .top) {
                    sideBadge("A", name: leftItem?.name)
                    Spacer(minLength: 80)
                    sideBadge("B", name: rightItem?.name)
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .allowsHitTesting(false)

                Rectangle()
                    .fill(Color.white.opacity(0.88))
                    .frame(width: 1)
                    .position(x: splitX, y: height / 2)
                    .allowsHitTesting(false)

                Circle()
                    .fill(Color.white)
                    .frame(width: 26, height: 26)
                    .overlay {
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.black.opacity(0.72))
                    }
                    .position(x: splitX, y: height / 2)
                    .shadow(color: .black.opacity(0.32), radius: 6, y: 2)
                    .allowsHitTesting(false)

                SplitDividerControl(
                    onDrag: { delta in
                        let minPosition = usableRange.lowerBound / width
                        let maxPosition = usableRange.upperBound / width
                        splitPosition = min(max(splitPosition + delta / width, minPosition), maxPosition)
                    },
                    onDragStart: { model.setDividerDragging(true) },
                    onDragEnd: { model.setDividerDragging(false) }
                )
                .frame(width: 34, height: height)
                .position(x: splitX, y: height / 2)
            }
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            }
        }
        .contextMenu {
            CanvasBackgroundMenu(selection: $background)
        }
    }

    /// 分割线允许停在两张图片当前都可见的水平区域内，直到图片两侧边缘。
    private func dividerRange(width: CGFloat, height: CGFloat, leftItem: ImageItem?, rightItem: ImageItem?) -> ClosedRange<CGFloat> {
        guard
            let leftRect = displayRect(for: leftItem, width: width, height: height),
            let rightRect = displayRect(for: rightItem, width: width, height: height)
        else { return 0...width }

        let minX = max(0, leftRect.minX, rightRect.minX)
        let maxX = min(width, leftRect.maxX, rightRect.maxX)
        guard maxX > minX else { return 0...width }
        return minX...maxX
    }

    private func displayRect(for item: ImageItem?, width: CGFloat, height: CGFloat) -> CGRect? {
        guard let item else { return nil }
        let metadata = ImageDecoder.metadata(at: item.url)
        let pixelSize = CGSize(
            width: max(CGFloat(metadata.pixelWidth), 1),
            height: max(CGFloat(metadata.pixelHeight), 1)
        )
        let scale = model.compareBaseScale * model.compareZoomScale
        guard scale > 0 else { return nil }
        let drawSize = CGSize(width: pixelSize.width * scale, height: pixelSize.height * scale)
        return CGRect(
            x: width / 2 - drawSize.width / 2 + model.comparePanOffset.x,
            y: height / 2 - drawSize.height / 2 + model.comparePanOffset.y,
            width: drawSize.width,
            height: drawSize.height
        )
    }

    @ViewBuilder
    private func sideBadge(_ title: String, name: String?) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.black.opacity(0.78))
                .frame(width: 18, height: 18)
                .background(Color(red: 0.65, green: 0.82, blue: 0.75), in: Capsule())
            Text(name ?? "选择图片")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))
                .lineLimit(1)
                .frame(maxWidth: 220, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1)
        }
    }
}

private struct CompareImageCanvas: View {
    let item: ImageItem
    let otherItem: ImageItem?
    let side: CompareSide
    let syncZoom: Bool
    @Binding var zoomScale: CGFloat
    @Binding var panOffset: CGPoint
    let sync: CompareCanvasSync
    let onBaseScaleChange: (CGFloat, CompareSide) -> Void
    let onDoubleClickZoom: (CGFloat) -> Void

    @State private var image: CGImage?
    @State private var fullImage: CGImage?
    @State private var fullResolutionTarget: String?

    var body: some View {
        GeometryReader { geometry in
            let base = baseScale(in: geometry.size)
            let pixels = pixelSize(of: item)
            Group {
                if let displayImage = fullImage ?? image {
                    ImageCanvasView(
                        image: displayImage,
                        imageID: item.id,
                        zoomScale: $zoomScale,
                        fitScaleOverride: base,
                        panOffset: $panOffset,
                        imagePixelSize: pixels,
                        resetTransformOnImageChange: false,
                        resetZoomOnImageChange: false,
                        zoomAnchor: .pointer,
                        onZoomChanged: { sync.applyZoom($0, from: side) },
                        onPanChanged: { sync.applyPan($0, from: side) },
                        onDoubleClickZoom: onDoubleClickZoom,
                        onMakeView: { sync.attach($0, side: side) },
                        onDismantleView: { sync.detach($0, side: side) }
                    )
                } else {
                    ProgressView().tint(.white.opacity(0.6))
                }
            }
            .task(id: base) {
                onBaseScaleChange(base, side)
            }
        }
        .task(id: item.id) {
            image = nil
            fullImage = nil
            fullResolutionTarget = nil
            let decoded = await ImageDecoder.decodeAsync(
                at: item.url,
                maxPixelSize: 3072,
                priority: .userInitiated
            )
            guard !Task.isCancelled else { return }
            image = decoded
            if zoomScale > 1.05 {
                loadFullResolution()
            }
        }
        .onChange(of: zoomScale) { _, newValue in
            if newValue > 1.05 {
                loadFullResolution()
            }
        }
    }

    /// 同步模式下两侧取相同的“适合窗口”比例，保证同一图片像素在两边的屏幕尺寸一致。
    private func baseScale(in size: CGSize) -> CGFloat {
        let own = fitScale(for: item, in: size)
        guard syncZoom, let otherItem else { return own }
        return min(own, fitScale(for: otherItem, in: size))
    }

    private func fitScale(for item: ImageItem, in size: CGSize) -> CGFloat {
        let pixels = pixelSize(of: item)
        guard size.width > 0, size.height > 0 else { return 1 }
        return min(size.width / pixels.width, size.height / pixels.height)
    }

    private func pixelSize(of item: ImageItem) -> CGSize {
        let metadata = ImageDecoder.metadata(at: item.url)
        return CGSize(
            width: max(CGFloat(metadata.pixelWidth), 1),
            height: max(CGFloat(metadata.pixelHeight), 1)
        )
    }

    private func loadFullResolution() {
        guard fullResolutionTarget != item.id else { return }
        fullResolutionTarget = item.id
        Task {
            let decoded = await ImageDecoder.fullImageAsync(at: item.url, priority: .utility)
            guard !Task.isCancelled, let decoded else { return }
            fullImage = decoded
        }
    }
}
