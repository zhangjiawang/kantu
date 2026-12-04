import SwiftUI
import CoreGraphics

struct CompareView: View {
    @ObservedObject var model: AppModel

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
        HStack(spacing: 1) {
            comparePane(
                title: "A",
                item: model.compareLeftItem,
                otherItem: model.compareRightItem,
                side: .left,
                zoom: leftZoom,
                pan: leftPan
            )
            comparePane(
                title: "B",
                item: model.compareRightItem,
                otherItem: model.compareLeftItem,
                side: .right,
                zoom: rightZoom,
                pan: rightPan
            )
        }
        .padding(.horizontal, 22)
        .padding(.top, 94)
        .padding(.bottom, 20)
        .background(Color(red: 0.025, green: 0.035, blue: 0.04))
    }

    @ViewBuilder
    private func comparePane(
        title: String,
        item: ImageItem?,
        otherItem: ImageItem?,
        side: CompareSide,
        zoom: Binding<CGFloat>,
        pan: Binding<CGPoint>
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
                Color(red: 0.055, green: 0.067, blue: 0.072)
                if let item {
                    CompareImageCanvas(
                        item: item,
                        otherItem: otherItem,
                        side: side,
                        syncZoom: model.syncCompareZoom,
                        zoomScale: zoom,
                        panOffset: pan,
                        onBaseScaleChange: { model.setCompareBaseScale($0, side: $1) }
                    )
                    .padding(8)
                    .contextMenu {
                        ImageContextMenu(model: model, item: item)
                    }
                } else {
                    ContentUnavailableView("没有可比较的图片", systemImage: "rectangle.split.2x1")
                }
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
        .background(Color(red: 0.07, green: 0.082, blue: 0.09))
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

private struct CompareImageCanvas: View {
    let item: ImageItem
    let otherItem: ImageItem?
    let side: CompareSide
    let syncZoom: Bool
    @Binding var zoomScale: CGFloat
    @Binding var panOffset: CGPoint
    let onBaseScaleChange: (CGFloat, CompareSide) -> Void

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
                        zoomAnchor: .pointer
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
