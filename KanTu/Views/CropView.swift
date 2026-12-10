import SwiftUI
import CoreGraphics

private enum CropAspect: String, CaseIterable, Identifiable {
    case free
    case square
    case widescreen
    case standard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .free: return "自由"
        case .square: return "1:1"
        case .widescreen: return "16:9"
        case .standard: return "4:3"
        }
    }

    var pixelRatio: CGFloat? {
        switch self {
        case .free: return nil
        case .square: return 1
        case .widescreen: return 16 / 9
        case .standard: return 4 / 3
        }
    }
}

struct CropView: View {
    let image: CGImage
    let onApply: (CGRect) -> Void
    let onCancel: () -> Void

    @State private var crop: CGRect
    @State private var dragStartCrop: CGRect?
    @State private var aspect: CropAspect = .free

    private enum Handle: CaseIterable, Identifiable {
        case topLeft, topRight, bottomLeft, bottomRight

        var id: String {
            switch self {
            case .topLeft: return "tl"
            case .topRight: return "tr"
            case .bottomLeft: return "bl"
            case .bottomRight: return "br"
            }
        }
    }

    init(
        image: CGImage,
        initialCrop: CGRect,
        onApply: @escaping (CGRect) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.image = image
        self.onApply = onApply
        self.onCancel = onCancel
        let clamped = initialCrop.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        _crop = State(initialValue: clamped.width > 0.01 ? clamped : CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            GeometryReader { geometry in
                let imageRect = fittedImageRect(in: geometry.size)
                let cropRect = screenRect(for: imageRect)

                ZStack {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: imageRect.width, height: imageRect.height)
                        .position(x: imageRect.midX, y: imageRect.midY)

                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: geometry.size))
                        path.addRect(cropRect)
                    }
                    .fill(Color.black.opacity(0.58), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)

                    Rectangle()
                        .stroke(Color.white, lineWidth: 1.5)
                        .frame(width: cropRect.width, height: cropRect.height)
                        .position(x: cropRect.midX, y: cropRect.midY)
                        .allowsHitTesting(false)

                    Path { path in
                        for index in 1...2 {
                            let x = cropRect.minX + cropRect.width * CGFloat(index) / 3
                            path.move(to: CGPoint(x: x, y: cropRect.minY))
                            path.addLine(to: CGPoint(x: x, y: cropRect.maxY))

                            let y = cropRect.minY + cropRect.height * CGFloat(index) / 3
                            path.move(to: CGPoint(x: cropRect.minX, y: y))
                            path.addLine(to: CGPoint(x: cropRect.maxX, y: y))
                        }
                    }
                    .stroke(Color.white.opacity(0.28), lineWidth: 0.5)
                    .allowsHitTesting(false)

                    Rectangle()
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                        .frame(width: cropRect.width, height: cropRect.height)
                        .position(x: cropRect.midX, y: cropRect.midY)
                        .gesture(moveGesture(imageRect: imageRect))

                    ForEach(Handle.allCases) { handle in
                        handleView(handle, imageRect: imageRect, cropRect: cropRect)
                    }

                    Text(pixelSizeText)
                        .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay {
                            Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1)
                        }
                        .position(x: cropRect.midX, y: max(cropRect.minY - 18, 60))
                        .allowsHitTesting(false)
                }
            }

            VStack {
                VStack(spacing: 3) {
                    Text("裁剪")
                        .font(.system(size: 13, weight: .semibold))
                    Text("拖动四角调整范围，拖动框内移动")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, 14)

                HStack(spacing: 6) {
                    ForEach(CropAspect.allCases) { preset in
                        Button {
                            applyAspect(preset)
                        } label: {
                            Text(preset.title)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(aspect == preset ? .white : .white.opacity(0.62))
                                .padding(.horizontal, 9)
                                .frame(height: 24)
                                .background(
                                    aspect == preset
                                        ? Color.white.opacity(0.18)
                                        : Color.white.opacity(0.06),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                        .help(preset == .free ? "自由比例" : "锁定 \(preset.title) 比例")
                    }
                }
                .padding(.top, 6)

                Spacer()

                HStack(spacing: 14) {
                    Button("取消") { onCancel() }

                    Button("全选") {
                        crop = CGRect(x: 0, y: 0, width: 1, height: 1)
                        applyAspect(aspect)
                    }

                    Spacer()

                    Button("应用裁剪") { onApply(crop) }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 40)
                .padding(.bottom, 24)
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private func fittedImageRect(in size: CGSize) -> CGRect {
        let available = CGRect(
            x: 40,
            y: 76,
            width: max(size.width - 80, 1),
            height: max(size.height - 172, 1)
        )
        let aspect = CGFloat(image.width) / CGFloat(max(image.height, 1))
        var width = available.width
        var height = width / aspect
        if height > available.height {
            height = available.height
            width = height * aspect
        }
        return CGRect(
            x: available.midX - width / 2,
            y: available.midY - height / 2,
            width: width,
            height: height
        )
    }

    private func screenRect(for imageRect: CGRect) -> CGRect {
        CGRect(
            x: imageRect.minX + crop.minX * imageRect.width,
            y: imageRect.minY + crop.minY * imageRect.height,
            width: crop.width * imageRect.width,
            height: crop.height * imageRect.height
        )
    }

    @ViewBuilder
    private func handleView(_ handle: Handle, imageRect: CGRect, cropRect: CGRect) -> some View {
        let point = handlePoint(handle, cropRect: cropRect)

        ZStack {
            Circle()
                .fill(Color.white)
                .frame(width: 14, height: 14)
                .overlay {
                    Circle().stroke(Color.black.opacity(0.35), lineWidth: 1)
                }
        }
        .frame(width: 30, height: 30)
        .contentShape(Rectangle())
        .position(point)
        .gesture(resizeGesture(handle, imageRect: imageRect))
    }

    private func handlePoint(_ handle: Handle, cropRect: CGRect) -> CGPoint {
        switch handle {
        case .topLeft: return CGPoint(x: cropRect.minX, y: cropRect.minY)
        case .topRight: return CGPoint(x: cropRect.maxX, y: cropRect.minY)
        case .bottomLeft: return CGPoint(x: cropRect.minX, y: cropRect.maxY)
        case .bottomRight: return CGPoint(x: cropRect.maxX, y: cropRect.maxY)
        }
    }

    private func moveGesture(imageRect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if dragStartCrop == nil { dragStartCrop = crop }
                guard let start = dragStartCrop else { return }
                let dx = value.translation.width / max(imageRect.width, 1)
                let dy = value.translation.height / max(imageRect.height, 1)
                var rect = start
                rect.origin.x = min(max(start.origin.x + dx, 0), 1 - start.width)
                rect.origin.y = min(max(start.origin.y + dy, 0), 1 - start.height)
                crop = rect
            }
            .onEnded { _ in dragStartCrop = nil }
    }

    private func resizeGesture(_ handle: Handle, imageRect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if dragStartCrop == nil { dragStartCrop = crop }
                guard let start = dragStartCrop else { return }
                let dx = value.translation.width / max(imageRect.width, 1)
                let dy = value.translation.height / max(imageRect.height, 1)
                crop = resized(start, handle: handle, dx: dx, dy: dy)
            }
            .onEnded { _ in dragStartCrop = nil }
    }

    private var pixelSizeText: String {
        let width = Int((crop.width * CGFloat(image.width)).rounded())
        let height = Int((crop.height * CGFloat(image.height)).rounded())
        return "\(width) × \(height)"
    }

    private var normalizedAspectRatio: CGFloat? {
        guard let ratio = aspect.pixelRatio else { return nil }
        let imageAspect = CGFloat(image.width) / CGFloat(max(image.height, 1))
        return ratio / max(imageAspect, 0.0001)
    }

    private func applyAspect(_ preset: CropAspect) {
        aspect = preset
        guard let ratio = normalizedAspectRatio else { return }

        let current = crop
        var width = current.width
        var height = width / ratio
        if height > current.height {
            height = current.height
            width = height * ratio
        }
        if width > 1 {
            width = 1
            height = width / ratio
        }
        if height > 1 {
            height = 1
            width = height * ratio
        }

        let center = CGPoint(x: current.midX, y: current.midY)
        var x = center.x - width / 2
        var y = center.y - height / 2
        x = min(max(x, 0), 1 - width)
        y = min(max(y, 0), 1 - height)
        crop = CGRect(x: x, y: y, width: width, height: height)
    }

    /// 比例锁开启时，先按自由拖拽得到候选框，再固定对角点套用比例。
    private func resized(_ rect: CGRect, handle: Handle, dx: CGFloat, dy: CGFloat) -> CGRect {
        let free = resizedFree(rect, handle: handle, dx: dx, dy: dy)
        guard let ratio = normalizedAspectRatio else { return free }

        var width = free.width
        var height = free.height
        if width / max(height, 0.0001) > ratio {
            width = height * ratio
        } else {
            height = width / ratio
        }

        let minSize: CGFloat = 0.04
        width = min(max(width, minSize), 1)
        height = min(max(height, minSize), 1)

        var origin: CGPoint
        switch handle {
        case .topLeft:
            origin = CGPoint(x: rect.maxX - width, y: rect.maxY - height)
        case .topRight:
            origin = CGPoint(x: rect.minX, y: rect.maxY - height)
        case .bottomLeft:
            origin = CGPoint(x: rect.maxX - width, y: rect.minY)
        case .bottomRight:
            origin = CGPoint(x: rect.minX, y: rect.minY)
        }

        origin.x = min(max(origin.x, 0), 1 - width)
        origin.y = min(max(origin.y, 0), 1 - height)
        return CGRect(origin: origin, size: CGSize(width: width, height: height))
    }

    private func resizedFree(_ rect: CGRect, handle: Handle, dx: CGFloat, dy: CGFloat) -> CGRect {
        let minSize: CGFloat = 0.04
        var minX = rect.minX
        var maxX = rect.maxX
        var minY = rect.minY
        var maxY = rect.maxY

        switch handle {
        case .topLeft:
            minX = min(max(minX + dx, 0), maxX - minSize)
            minY = min(max(minY + dy, 0), maxY - minSize)
        case .topRight:
            maxX = max(min(maxX + dx, 1), minX + minSize)
            minY = min(max(minY + dy, 0), maxY - minSize)
        case .bottomLeft:
            minX = min(max(minX + dx, 0), maxX - minSize)
            maxY = max(min(maxY + dy, 1), minY + minSize)
        case .bottomRight:
            maxX = max(min(maxX + dx, 1), minX + minSize)
            maxY = max(min(maxY + dy, 1), minY + minSize)
        }

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
