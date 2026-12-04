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
        .background(
            RadialGradient(
                colors: [Color(red: 0.105, green: 0.14, blue: 0.14), Color(red: 0.035, green: 0.047, blue: 0.05)],
                center: .top,
                startRadius: 40,
                endRadius: 900
            )
        )
    }
}

private struct GridImageCell: View {
    let item: ImageItem
    let selected: Bool
    let onSelect: () -> Void
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ThumbnailView(url: item.url, contentMode: .fill, maxPixelSize: 720)
                .frame(height: 122)
                .frame(maxWidth: .infinity)
                .clipped()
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
        .background(selected ? Color.white.opacity(0.065) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(selected ? Color(red: 0.55, green: 0.73, blue: 0.66).opacity(0.78) : Color.clear, lineWidth: 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture(count: 2, perform: onOpen)
        .onTapGesture(count: 1, perform: onSelect)
        .help("单击选择 · 双击打开")
    }
}
