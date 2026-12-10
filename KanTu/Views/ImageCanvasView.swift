import AppKit
import SwiftUI

enum ImageZoomAnchor {
    case center
    case pointer
}

struct ImageViewport {
    /// 归一化可见区域，原点在左上。
    let visibleRect: CGRect
    /// 当前预览图一个像素对应多少视图点。
    let scale: CGFloat
}

struct ImageCanvasView: NSViewRepresentable {
    let image: CGImage?
    let imageID: String?
    @Binding var zoomScale: CGFloat

    /// 比较模式用：按原图像素定义的“适合窗口”比例，保证两侧倍率一致。
    var fitScaleOverride: CGFloat?
    /// 比较模式用：与另一侧共享的平移量。
    var panOffset: Binding<CGPoint>?
    /// 原图像素尺寸；预览图可能小于原图，绘制矩形需要按原始尺寸计算。
    var imagePixelSize: CGSize?
    /// 比较模式切换图片时保留平移位置。
    var resetTransformOnImageChange: Bool = true
    /// 翻页时保留缩放，只把平移复位到中心。
    var resetZoomOnImageChange: Bool = true
    /// 捏合缩放的锚点：浏览模式围绕中心，比较模式跟随指针。
    var zoomAnchor: ImageZoomAnchor = .center
    /// 超大图放大时叠加的高清局部图。
    var roiImage: CGImage?
    /// ROI 在整图坐标系中的归一化矩形，原点左上。
    var roiSourceRect: CGRect = .zero
    var onViewportChanged: ((ImageViewport) -> Void)?
    /// 缩放回调；提供时优先于绑定写回，供比较模式做两侧实时同步。
    var onZoomChanged: ((CGFloat) -> Void)?
    /// 平移回调；提供时优先于绑定写回。
    var onPanChanged: ((CGPoint) -> Void)?
    /// 鼠标在画布上移动/进入时回调；用于低频显示工具栏，不经过 SwiftUI hover。
    var onPointerActivity: (() -> Void)?
    /// 双击画布在适合窗口与 1:1 像素间切换；回调值为相对适合窗口的倍率。
    var onDoubleClickZoom: ((CGFloat) -> Void)?
    /// 动图播放器需要直接持有 NSView；创建时回传。
    var onMakeView: ((InteractiveImageNSView) -> Void)?
    /// 画布被 SwiftUI 拆除时回传，用于停止动图播放器。
    var onDismantleView: ((InteractiveImageNSView) -> Void)?
    /// 捏合开始/结束回调；用于把大图解码推迟到手势结束后。
    var onMagnifyBegan: (() -> Void)?
    var onMagnifyEnded: ((CGFloat) -> Void)?

    init(
        image: CGImage?,
        imageID: String?,
        zoomScale: Binding<CGFloat>,
        fitScaleOverride: CGFloat? = nil,
        panOffset: Binding<CGPoint>? = nil,
        imagePixelSize: CGSize? = nil,
        resetTransformOnImageChange: Bool = true,
        resetZoomOnImageChange: Bool = true,
        zoomAnchor: ImageZoomAnchor = .center,
        roiImage: CGImage? = nil,
        roiSourceRect: CGRect = .zero,
        onViewportChanged: ((ImageViewport) -> Void)? = nil,
        onZoomChanged: ((CGFloat) -> Void)? = nil,
        onPanChanged: ((CGPoint) -> Void)? = nil,
        onPointerActivity: (() -> Void)? = nil,
        onDoubleClickZoom: ((CGFloat) -> Void)? = nil,
        onMakeView: ((InteractiveImageNSView) -> Void)? = nil,
        onDismantleView: ((InteractiveImageNSView) -> Void)? = nil,
        onMagnifyBegan: (() -> Void)? = nil,
        onMagnifyEnded: ((CGFloat) -> Void)? = nil
    ) {
        self.image = image
        self.imageID = imageID
        self._zoomScale = zoomScale
        self.fitScaleOverride = fitScaleOverride
        self.panOffset = panOffset
        self.imagePixelSize = imagePixelSize
        self.resetTransformOnImageChange = resetTransformOnImageChange
        self.resetZoomOnImageChange = resetZoomOnImageChange
        self.zoomAnchor = zoomAnchor
        self.roiImage = roiImage
        self.roiSourceRect = roiSourceRect
        self.onViewportChanged = onViewportChanged
        self.onZoomChanged = onZoomChanged
        self.onPanChanged = onPanChanged
        self.onPointerActivity = onPointerActivity
        self.onDoubleClickZoom = onDoubleClickZoom
        self.onMakeView = onMakeView
        self.onDismantleView = onDismantleView
        self.onMagnifyBegan = onMagnifyBegan
        self.onMagnifyEnded = onMagnifyEnded
    }

    func makeNSView(context: Context) -> InteractiveImageNSView {
        let view = InteractiveImageNSView()
        configure(view)
        view.onPointerActivity = { [weak view] in
            guard view != nil else { return }
            onPointerActivity?()
        }
        view.onDismantle = { [weak view] in
            guard let view else { return }
            onDismantleView?(view)
        }
        onMakeView?(view)
        return view
    }

    static func dismantleNSView(_ nsView: InteractiveImageNSView, coordinator: ()) {
        nsView.onDismantle?()
        nsView.onDismantle = nil
    }

    func updateNSView(_ nsView: InteractiveImageNSView, context: Context) {
        configure(nsView)
        nsView.onPointerActivity = { [weak nsView] in
            guard nsView != nil else { return }
            onPointerActivity?()
        }
        // 播放期间由 AnimationPlayer 直接替换 image；静态回写会覆盖当前帧。
        if !nsView.isShowingAnimationFrame {
            nsView.setImage(image, identifier: imageID, pixelSize: imagePixelSize)
        }
        nsView.finishStaleMagnifyIfNeeded()
        // 捏合中的视图以内部状态为准，避免外部绑定晚一拍回写导致画面漂移。
        if !nsView.isMagnifying {
            nsView.setZoomScale(zoomScale)
            if let panOffset {
                nsView.setPanOffset(panOffset.wrappedValue)
            }
        }
    }

    private func configure(_ nsView: InteractiveImageNSView) {
        nsView.onZoomChanged = { value in
            if let onZoomChanged {
                onZoomChanged(value)
            } else {
                DispatchQueue.main.async { zoomScale = value }
            }
        }
        nsView.onPanChanged = { value in
            if let onPanChanged {
                onPanChanged(value)
            } else {
                panOffset?.wrappedValue = value
            }
        }
        nsView.fitScaleOverride = fitScaleOverride
        nsView.resetTransformOnImageChange = resetTransformOnImageChange
        nsView.resetZoomOnImageChange = resetZoomOnImageChange
        nsView.zoomAnchor = zoomAnchor
        nsView.roiImage = roiImage
        nsView.roiSourceRect = roiSourceRect
        nsView.onViewportChanged = onViewportChanged
        nsView.onDoubleClickZoom = onDoubleClickZoom
        nsView.onMagnifyBegan = onMagnifyBegan
        nsView.onMagnifyEnded = onMagnifyEnded
    }
}

final class InteractiveImageNSView: NSView {
    private(set) var image: CGImage?
    private var imageIdentifier: String?
    private var pixelSize: CGSize?
    private(set) var zoomScale: CGFloat = 1
    private var panOffset = CGPoint.zero
    var currentPanOffset: CGPoint { panOffset }
    private var lastMagnifyTime: TimeInterval = 0
    private var gestureAnchor: CGPoint?
    private(set) var isMagnifying = false

    var fitScaleOverride: CGFloat? {
        didSet {
            if oldValue != fitScaleOverride {
                needsDisplay = true
            }
        }
    }
    var resetTransformOnImageChange = true
    var resetZoomOnImageChange = true
    var zoomAnchor: ImageZoomAnchor = .center
    var roiImage: CGImage? {
        didSet {
            if oldValue !== roiImage {
                needsDisplay = true
            }
        }
    }
    var roiSourceRect: CGRect = .zero {
        didSet {
            if oldValue != roiSourceRect {
                needsDisplay = true
            }
        }
    }
    var onViewportChanged: ((ImageViewport) -> Void)?
    var onZoomChanged: ((CGFloat) -> Void)?
    var onPanChanged: ((CGPoint) -> Void)?
    var onPointerActivity: (() -> Void)?
    var onDoubleClickZoom: ((CGFloat) -> Void)?
    var onDismantle: (() -> Void)?
    var onMagnifyBegan: (() -> Void)?
    var onMagnifyEnded: ((CGFloat) -> Void)?

    private var pointerTrackingArea: NSTrackingArea?
    private var topHoverTrackingArea: NSTrackingArea?

    private(set) var isShowingAnimationFrame = false
    private var animationGeneration: UUID?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // NSTrackingArea 的 .mouseMoved 需要窗口接收 mouseMoved 事件。
        window?.acceptsMouseMovedEvents = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let pointerTrackingArea {
            removeTrackingArea(pointerTrackingArea)
        }
        if let topHoverTrackingArea {
            removeTrackingArea(topHoverTrackingArea)
        }
        // 整个画布只跟踪进入/离开，避免鼠标在图片上滑动时持续产生 mouseMoved。
        let enterArea = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(enterArea)
        pointerTrackingArea = enterArea

        // 只在顶部工具栏区域跟踪移动，用来重新唤出自动隐藏的工具栏。
        let topRect = CGRect(x: 0, y: bounds.height - 100, width: bounds.width, height: 100)
        let topArea = NSTrackingArea(
            rect: topRect,
            options: [.mouseMoved, .activeInKeyWindow],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(topArea)
        topHoverTrackingArea = topArea
    }

    override func mouseMoved(with event: NSEvent) {
        onPointerActivity?()
    }

    override func mouseEntered(with event: NSEvent) {
        onPointerActivity?()
    }

    override func mouseDown(with event: NSEvent) {
        onPointerActivity?()
        window?.makeFirstResponder(self)
        guard event.clickCount == 2 else { return }
        let sourceSize = pixelSize ?? CGSize(
            width: image?.width ?? 0,
            height: image?.height ?? 0
        )
        let base = baseFitScale(for: sourceSize)
        guard base > 0 else { return }
        let target = zoomScale <= 1.01 ? ZoomSettings.clamp(1 / base) : 1
        onDoubleClickZoom?(target)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.isOpaque = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        panOffset = clampPan(panOffset)
        needsDisplay = true
        notifyViewportChanged()
    }

    func setImage(_ newImage: CGImage?, identifier: String?, pixelSize newPixelSize: CGSize?) {
        let changed = imageIdentifier != identifier
        let sizeChanged = pixelSize != newPixelSize
        if changed || image !== newImage || sizeChanged {
            image = newImage
            imageIdentifier = identifier
            pixelSize = newPixelSize
            if changed {
                if resetZoomOnImageChange {
                    zoomScale = 1
                    onZoomChanged?(1)
                }
                if resetTransformOnImageChange {
                    panOffset = .zero
                    notifyPanChanged()
                }
            }
            needsDisplay = true
            notifyViewportChanged()
        }
    }

    // MARK: - 动图帧

    /// 播放器接管画布：只换帧位图，不改变像素尺寸、缩放、平移或 ROI。
    func beginAnimationFrames(generation: UUID) {
        // 首帧真正到达前不要挡住静态 image 回写；解码失败时仍能显示预览/首帧。
        animationGeneration = generation
    }

    func updateAnimationFrame(_ frame: CGImage, generation: UUID) {
        guard animationGeneration == generation else { return }
        isShowingAnimationFrame = true
        image = frame
        needsDisplay = true
    }

    func endAnimationFrames(generation: UUID) {
        guard animationGeneration == generation else { return }
        animationGeneration = nil
        isShowingAnimationFrame = false
    }

    /// 播放目标像素尺寸：窗口点尺寸 × 屏幕缩放。
    var displayTargetPixelSize: CGFloat {
        let scale = window?.backingScaleFactor ?? 2
        let longest = max(bounds.width, bounds.height)
        return longest > 0 ? longest * scale : 1600
    }

    func setZoomScale(_ value: CGFloat) {
        let clamped = ZoomSettings.clamp(value)
        guard abs(clamped - zoomScale) > 0.001 else { return }
        zoomScale = clamped
        if abs(zoomScale - 1) < 0.001 {
            zoomScale = 1
            if panOffset != .zero {
                panOffset = .zero
                notifyPanChanged()
            }
        }
        needsDisplay = true
        notifyViewportChanged()
    }

    func setPanOffset(_ value: CGPoint) {
        let clamped = clampPan(value)
        guard abs(clamped.x - panOffset.x) > 0.001 || abs(clamped.y - panOffset.y) > 0.001 else { return }
        panOffset = clamped
        needsDisplay = true
        notifyViewportChanged()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(dirtyRect)
        guard let image else { return }

        let sourceSize = pixelSize ?? CGSize(width: image.width, height: image.height)
        guard sourceSize.width > 0, sourceSize.height > 0 else { return }
        let baseScale = baseFitScale(for: sourceSize)
        guard baseScale > 0 else { return }

        let scale = baseScale * zoomScale
        let drawSize = CGSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
        let rect = CGRect(
            x: bounds.midX - drawSize.width / 2 + panOffset.x,
            y: bounds.midY - drawSize.height / 2 + panOffset.y,
            width: drawSize.width,
            height: drawSize.height
        )

        context.saveGState()
        // 捏合过程中降低插值成本，手势结束后再恢复高清重绘。
        let interpolation: CGInterpolationQuality = isMagnifying ? .low : .high
        context.interpolationQuality = interpolation

        let visible = rect.intersection(bounds)
        let visibleAreaRatio = visible.isEmpty
            ? 0
            : (visible.width / rect.width) * (visible.height / rect.height)
        if isMagnifying, visibleAreaRatio > 0.6 {
            // 低倍率捏合时可见区域接近整张图，cropping 几乎没有收益；
            // 直接缩放预览图，避免每个事件都创建一次大子图。
            context.draw(image, in: rect)
        } else if !visible.isEmpty {
            // 超大整图直接 draw 整张会触发 CoreGraphics 的降采样路径；
            // 只裁出可见源区域再绘制，保持像素级清晰且不重新解码。
            let bitmapSize = CGSize(width: image.width, height: image.height)
            let sourceRect = CGRect(
                x: (visible.minX - rect.minX) / rect.width * bitmapSize.width,
                y: (rect.maxY - visible.maxY) / rect.height * bitmapSize.height,
                width: visible.width / rect.width * bitmapSize.width,
                height: visible.height / rect.height * bitmapSize.height
            ).integral.intersection(CGRect(origin: .zero, size: bitmapSize))
            if sourceRect.width >= 1,
               sourceRect.height >= 1,
               let cropped = image.cropping(to: sourceRect) {
                context.draw(cropped, in: visible)
            } else {
                context.draw(image, in: rect)
            }
        }

        if !isMagnifying,
           let roiImage,
           roiSourceRect.width > 0,
           roiSourceRect.height > 0 {
            let roiViewRect = CGRect(
                x: rect.minX + roiSourceRect.minX * rect.width,
                y: rect.minY + (1 - roiSourceRect.maxY) * rect.height,
                width: roiSourceRect.width * rect.width,
                height: roiSourceRect.height * rect.height
            )
            context.clip(to: rect)
            context.interpolationQuality = interpolation
            context.draw(roiImage, in: roiViewRect)
        }
        context.restoreGState()
    }

    override func magnify(with event: NSEvent) {
        let now = ProcessInfo.processInfo.systemUptime
        let phase = event.phase

        // 只在手势开始时记录一次锚点。若每个事件都重新读取指针位置，
        // 指针轻微抖动会被当成平移，出现“边缩放边移动”的漂移。
        if phase == .began || gestureAnchor == nil || now - lastMagnifyTime > 0.25 {
            switch zoomAnchor {
            case .center:
                gestureAnchor = CGPoint(x: bounds.midX, y: bounds.midY)
            case .pointer:
                gestureAnchor = convert(event.locationInWindow, from: nil)
            }
            if !isMagnifying { onMagnifyBegan?() }
            isMagnifying = true
        }
        lastMagnifyTime = now

        let anchor = gestureAnchor ?? CGPoint(x: bounds.midX, y: bounds.midY)
        let factor = max(0.05, 1 + event.magnification)
        applyZoom(zoomScale * factor, anchoredAt: anchor)

        if phase == .ended || phase == .cancelled {
            endMagnifyGesture()
        }
    }

    private func endMagnifyGesture() {
        gestureAnchor = nil
        let wasMagnifying = isMagnifying
        isMagnifying = false
        if wasMagnifying {
            needsDisplay = true
            // 用画布内部最终倍率通知，避免绑定异步回写导致结束倍率判断滞后。
            onMagnifyEnded?(zoomScale)
        }
    }

    /// 某些设备不发送 `.ended`，超过 0.3 秒没有 magnify 事件就视为手势结束。
    func finishStaleMagnifyIfNeeded() {
        guard isMagnifying else { return }
        if ProcessInfo.processInfo.systemUptime - lastMagnifyTime > 0.30 {
            endMagnifyGesture()
        }
    }

    override func scrollWheel(with event: NSEvent) {
        // 双指滑动直接平移放大后的图片，方向始终跟随手指。
        // 单指/三指拖动不再用于平移图片；三指系统拖移由窗口自身处理。
        guard event.hasPreciseScrollingDeltas, zoomScale > 1.001 else {
            super.scrollWheel(with: event)
            return
        }
        // 整个捏合手势期间都忽略滚动事件，避免触控板同时送出滚动量造成平移。
        let now = ProcessInfo.processInfo.systemUptime
        if isMagnifying, now - lastMagnifyTime > 0.30 {
            endMagnifyGesture()
        }
        guard !isMagnifying else { return }
        // 系统会按“自然滚动”偏好反转 delta；这里归一化，保证图片始终跟随手势。
        let direction: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        panOffset.x += event.scrollingDeltaX * direction
        panOffset.y -= event.scrollingDeltaY * direction
        panOffset = clampPan(panOffset)
        needsDisplay = true
        notifyPanChanged()
        notifyViewportChanged()
    }

    private func baseFitScale(for sourceSize: CGSize) -> CGFloat {
        if let fitScaleOverride, fitScaleOverride > 0 {
            return fitScaleOverride
        }
        guard bounds.width > 0, bounds.height > 0 else { return 0 }
        return min(bounds.width / sourceSize.width, bounds.height / sourceSize.height)
    }

    private func applyZoom(_ value: CGFloat, anchoredAt anchor: CGPoint) {
        let newZoom = ZoomSettings.clamp(value)
        guard abs(newZoom - zoomScale) > 0.0005 else { return }

        let oldZoom = max(zoomScale, 0.001)
        let centerRelative = CGPoint(x: anchor.x - bounds.midX, y: anchor.y - bounds.midY)
        let imagePoint = CGPoint(
            x: (centerRelative.x - panOffset.x) / oldZoom,
            y: (centerRelative.y - panOffset.y) / oldZoom
        )
        var newPan = CGPoint(
            x: centerRelative.x - imagePoint.x * newZoom,
            y: centerRelative.y - imagePoint.y * newZoom
        )
        newPan = clampPan(newPan, zoom: newZoom)

        zoomScale = newZoom
        if abs(newZoom - 1) < 0.001 {
            zoomScale = 1
            newPan = .zero
        }
        panOffset = newPan
        onZoomChanged?(zoomScale)
        notifyPanChanged()
        needsDisplay = true
        notifyViewportChanged()
    }

    /// 把平移限制在图片范围内，避免放大后把图片拖出视野。
    private func clampPan(_ value: CGPoint, zoom: CGFloat? = nil) -> CGPoint {
        guard let image else { return .zero }
        let sourceSize = pixelSize ?? CGSize(width: image.width, height: image.height)
        return ViewportMath.clampPan(
            value,
            baseScale: baseFitScale(for: sourceSize),
            zoom: zoom ?? zoomScale,
            imageSize: sourceSize,
            viewportSize: bounds.size
        )
    }

    private func notifyPanChanged() {
        onPanChanged?(panOffset)
    }

    private func notifyViewportChanged() {
        guard
            let image,
            bounds.width > 0,
            bounds.height > 0
        else { return }

        let sourceSize = pixelSize ?? CGSize(width: image.width, height: image.height)
        guard sourceSize.width > 0, sourceSize.height > 0 else { return }
        let baseScale = baseFitScale(for: sourceSize)
        guard baseScale > 0 else { return }

        let scale = baseScale * zoomScale
        let drawSize = CGSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
        let imageRect = CGRect(
            x: bounds.midX - drawSize.width / 2 + panOffset.x,
            y: bounds.midY - drawSize.height / 2 + panOffset.y,
            width: drawSize.width,
            height: drawSize.height
        )
        let visible = imageRect.intersection(bounds)
        guard !visible.isEmpty else {
            onViewportChanged?(ImageViewport(visibleRect: .zero, scale: scale))
            return
        }

        let normalized = CGRect(
            x: (visible.minX - imageRect.minX) / imageRect.width,
            y: (imageRect.maxY - visible.maxY) / imageRect.height,
            width: visible.width / imageRect.width,
            height: visible.height / imageRect.height
        ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        onViewportChanged?(ImageViewport(visibleRect: normalized, scale: scale))
    }
}
