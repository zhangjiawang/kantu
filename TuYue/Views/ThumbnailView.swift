import SwiftUI
import CoreGraphics

struct ThumbnailView: View {
    let url: URL
    var contentMode: ContentMode = .fill
    var maxPixelSize: Int = 720

    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Rectangle().fill(Color.white.opacity(0.055))
                    .overlay { ProgressView().controlSize(.small).tint(.white.opacity(0.45)) }
            }
        }
        .task(id: url) {
            image = nil
            let decoded = await ImageDecoder.thumbnailAsync(
                at: url,
                maxPixelSize: maxPixelSize,
                priority: .utility
            )
            guard !Task.isCancelled else { return }
            image = decoded
        }
    }
}

struct LargePreviewView: View {
    let url: URL
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
            } else {
                ProgressView().tint(.white.opacity(0.6))
            }
        }
        .task(id: url) {
            image = nil
            let decoded = await ImageDecoder.decodeAsync(
                at: url,
                maxPixelSize: 4096,
                priority: .userInitiated
            )
            guard !Task.isCancelled else { return }
            image = decoded
        }
    }
}
