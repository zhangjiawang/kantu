import SwiftUI

struct GridView: View {
    @ObservedObject var model: AppModel
    private let columns = [GridItem(.adaptive(minimum: 174, maximum: 260), spacing: 20)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                ForEach(model.filteredImages) { item in
                    GridImageCell(
                        item: item,
                        selected: model.currentItem?.id == item.id,
                        onSelect: { model.selectImage(item) },
                        onOpen: {
                            model.selectImage(item)
                            model.setMode(.browse)
                        }
                    )
                    .contextMenu {
                        ImageContextMenu(model: model, item: item)
                    }
                }
            }
            .padding(.horizontal, 34)
            .padding(.top, 104)
            .padding(.bottom, 36)
        }
        .background(Color.black.opacity(0.10))
    }
}

private struct GridImageCell: View {
    let item: ImageItem
    let selected: Bool
    let onSelect: () -> Void
    let onOpen: () -> Void

    @State private var isHovering = false
    @State private var animationBadge: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .topLeading) {
                GeometryReader { proxy in
                    ThumbnailView(url: item.url, contentMode: .fill, maxPixelSize: 720)
                        .frame(width: proxy.size.width, height: 122)
                        .clipped()
                }

                if let animationBadge {
                    Text(animationBadge)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.black.opacity(0.82))
                        .padding(.horizontal, 6)
                        .frame(height: 16)
                        .background(Color(red: 0.98, green: 0.82, blue: 0.38).opacity(0.92), in: Capsule())
                        .padding(7)
                        .help("动图")
                }
            }
            .frame(height: 122)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.black)
                        .padding(5)
                        .background(Color(red: 0.65, green: 0.82, blue: 0.75), in: RoundedRectangle(cornerRadius: 5))
                        .padding(7)
                }
            }

            Text(item.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.88))
                .lineLimit(1)
            Text("\(item.fileExtension) · \(item.fileSizeText)")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.44))
        }
        .padding(7)
        .background(
            selected
                ? Color.white.opacity(0.065)
                : (isHovering ? Color.white.opacity(0.035) : Color.clear),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                    selected
                        ? Color(red: 0.55, green: 0.73, blue: 0.66).opacity(0.78)
                        : (isHovering ? Color.white.opacity(0.18) : Color.clear),
                    lineWidth: 1
                )
        }
        .shadow(color: isHovering ? Color.black.opacity(0.24) : Color.clear, radius: isHovering ? 10 : 0, y: isHovering ? 4 : 0)
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
        .onTapGesture(count: 2, perform: onOpen)
        .onTapGesture(count: 1, perform: onSelect)
        .help("单击选择 · 双击打开")
        .task(id: item.id) {
            let badge = await Task.detached(priority: .utility) {
                Self.animationBadgeText(for: item)
            }.value
            guard !Task.isCancelled else { return }
            animationBadge = badge
        }
    }

    private static func animationBadgeText(for item: ImageItem) -> String? {
        guard AnimationDecoder.info(at: item.url) != nil else { return nil }
        switch item.fileExtension.uppercased() {
        case "GIF": return "GIF"
        case "PNG": return "APNG"
        case "WEBP": return "WEBP"
        default: return "动图"
        }
    }
}
