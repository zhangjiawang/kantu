import Foundation
import CoreGraphics

/// 进程内图片缓存，按 URL + 目标像素尺寸缓存已解码的 `CGImage`。
///
/// 使用 `NSCache`，在系统内存压力下会自动回收；总成本上限按解码后的
/// 字节数计算，避免一次打开多张高分辨率图片后无界增长。
final class ImageCache {
    static let shared = ImageCache()

    private final class Box {
        let image: CGImage

        init(_ image: CGImage) {
            self.image = image
        }
    }

    private let cache = NSCache<NSString, Box>()

    private init() {
        // 256 MB：一张 50MP 原图（约 192 MB）+ 当前预览与相邻预加载。
        cache.totalCostLimit = 256 * 1024 * 1024
        cache.countLimit = 512
    }

    func image(forKey key: String) -> CGImage? {
        cache.object(forKey: key as NSString)?.image
    }

    func insert(_ image: CGImage, forKey key: String) {
        let cost = image.bytesPerRow * image.height
        cache.setObject(Box(image), forKey: key as NSString, cost: cost)
    }

    func remove(forKey key: String) {
        cache.removeObject(forKey: key as NSString)
    }

    func removeAll() {
        cache.removeAllObjects()
    }
}
