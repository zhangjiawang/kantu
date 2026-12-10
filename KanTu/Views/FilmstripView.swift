import SwiftUI

struct FilmstripView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Text("\(model.images.count) 张")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.leading, 4)

            ScrollView(.horizontal) {
                ScrollViewReader { proxy in
                    LazyHStack(spacing: 9) {
                        ForEach(model.images.indices, id: \.self) { index in
                            let item = model.images[index]
                            Button {
                                model.selectImage(at: index)
                            } label: {
                                VStack(spacing: 4) {
                                    ThumbnailView(url: item.url, contentMode: .fill, maxPixelSize: 360)
                                        .frame(width: 78, height: 52)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 5)
                                                .stroke(index == model.currentIndex ? Color(red: 0.65, green: 0.82, blue: 0.75) : Color.white.opacity(0.08), lineWidth: index == model.currentIndex ? 1.5 : 1)
                                        }
                                    Text(item.name)
                                        .font(.system(size: 9))
                                        .foregroundStyle(index == model.currentIndex ? .white : .white.opacity(0.52))
                                        .lineLimit(1)
                                        .frame(width: 80)
                                }
                            }
                            .id(index)
                            .buttonStyle(.plain)
                            .contextMenu {
                                ImageContextMenu(model: model, item: item)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .onAppear {
                        proxy.scrollTo(model.currentIndex, anchor: .center)
                    }
                    .onChange(of: model.currentIndex) { _, newIndex in
                        withAnimation(.easeInOut(duration: 0.18)) {
                            proxy.scrollTo(newIndex, anchor: .center)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)

            Button { model.showFilmstrip = false } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("隐藏缩略图")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: 900, maxHeight: 94)
        .floatingGlass(cornerRadius: 16)
        .edgeSpotlight(cornerRadius: 16)
    }
}
