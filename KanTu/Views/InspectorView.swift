import SwiftUI

struct InspectorView: View {
    @ObservedObject var model: AppModel
    @State private var histogram: HistogramData?

    var body: some View {
        let metadata = model.currentMetadata
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                Text("图片信息")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Button { model.showInspector = false } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .buttonStyle(.plain)
            }

            if let item = model.currentItem {
                ThumbnailView(url: item.url, contentMode: .fit, maxPixelSize: 900)
                    .frame(height: 124)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 8))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                histogramView

                Text(item.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(2)
                    .textSelection(.enabled)

                Divider().overlay(Color.white.opacity(0.1))

                let summaryParts = [
                    metadata.pixelWidth > 0 ? "\(metadata.pixelWidth) × \(metadata.pixelHeight) px" : "",
                    metadata.format,
                    item.fileSizeText,
                    metadata.colorSpace
                ].filter { !$0.isEmpty && $0 != "—" }
                Text(summaryParts.joined(separator: "  ·  "))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.78))
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                infoRow("拍摄时间", value: metadata.creationDate)
                infoRow("相机", value: metadata.camera)
                infoRow("镜头", value: metadata.lens)
                infoRow("曝光", value: metadata.exposure)
                infoRow("光圈", value: metadata.aperture)
                infoRow("感光度", value: metadata.iso)
                infoRow("焦距", value: metadata.focalLength)
                infoRow("GPS", value: metadata.gps)

                Divider().overlay(Color.white.opacity(0.1))
                Text(item.url.path)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.43))
                    .textSelection(.enabled)
                    .lineLimit(4)
            } else {
                Text("打开图片后显示详细信息")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer(minLength: 0)
            }
        }
        .padding(15)
        .frame(width: 270, alignment: .leading)
        .frame(maxHeight: 720)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .floatingGlass(cornerRadius: 17)
        .edgeSpotlight(cornerRadius: 17)
        .task(id: model.currentItem?.id) {
            guard let image = model.displayImage else {
                histogram = nil
                return
            }
            let data = await Task.detached(priority: .utility) {
                ImageHistogram.compute(for: image)
            }.value
            histogram = data
        }
    }

    private var histogramView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("直方图")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.48))
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.black.opacity(0.25))
                if let histogram {
                    HistogramCanvas(data: histogram)
                } else {
                    Text("计算中…")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .frame(height: 72)
        }
    }

    @ViewBuilder
    private func infoRow(_ title: String, value: String) -> some View {
        if !value.isEmpty && value != "—" {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.48))
                Spacer(minLength: 10)
                Text(value)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.86))
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
            }
        }
    }
}

private struct HistogramCanvas: View {
    let data: HistogramData

    var body: some View {
        Canvas { context, size in
            let peak = max(data.peak, 0.001)
            func path(for values: [CGFloat]) -> Path {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: size.height))
                for i in 0..<256 {
                    let x = size.width * CGFloat(i) / 255
                    let y = size.height - (values[i] / peak) * size.height * 0.92
                    p.addLine(to: CGPoint(x: x, y: y))
                }
                p.addLine(to: CGPoint(x: size.width, y: size.height))
                p.closeSubpath()
                return p
            }
            let channels: [([CGFloat], Color)] = [
                (data.red, Color.red.opacity(0.5)),
                (data.green, Color.green.opacity(0.5)),
                (data.blue, Color.blue.opacity(0.5))
            ]
            for (values, color) in channels {
                context.fill(path(for: values), with: .color(color))
            }
            context.stroke(path(for: data.luminance), with: .color(.white.opacity(0.65)), lineWidth: 1)
        }
        .padding(4)
        .allowsHitTesting(false)
    }
}
