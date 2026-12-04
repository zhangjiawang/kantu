import SwiftUI

struct InspectorView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let metadata = model.currentMetadata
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

                Text(item.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(2)
                    .textSelection(.enabled)

                Divider().overlay(Color.white.opacity(0.1))

                infoRow("尺寸", value: metadata.pixelWidth > 0 ? "\(metadata.pixelWidth) × \(metadata.pixelHeight) px" : "读取中")
                infoRow("格式", value: metadata.format)
                infoRow("大小", value: item.fileSizeText)
                infoRow("色彩", value: metadata.colorSpace)
                infoRow("拍摄时间", value: metadata.creationDate)
                infoRow("相机", value: metadata.camera)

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
        .padding(15)
        .frame(width: 270, alignment: .leading)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .floatingGlass(cornerRadius: 17)
    }

    private func infoRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.48))
            Spacer(minLength: 10)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.86))
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
    }
}
