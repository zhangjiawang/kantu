import Foundation

/// 比较侧优先使用外部图片，否则回退到当前图库索引。
enum CompareItemResolver {
    static func item(external: ImageItem?, images: [ImageItem], index: Int) -> ImageItem? {
        external ?? (images.indices.contains(index) ? images[index] : nil)
    }
}
