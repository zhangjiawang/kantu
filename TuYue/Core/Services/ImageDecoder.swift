import Foundation
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics

struct ImageMetadata {
    let pixelWidth: Int
    let pixelHeight: Int
    let format: String
    let colorSpace: String
    let creationDate: String
    let camera: String

    static let empty = ImageMetadata(
        pixelWidth: 0,
        pixelHeight: 0,
        format: "—",
        colorSpace: "—",
        creationDate: "—",
        camera: "—"
    )
}

enum ImageDecoder {
    private static let imageCache = ImageCache.shared
    private static let metadataCache = NSCache<NSString, MetadataBox>()
    private static let fullKeyLock = NSLock()
    private static var fullImageKeys: [String: String] = [:]

    private final class MetadataBox {
        let value: ImageMetadata

        init(_ value: ImageMetadata) {
            self.value = value
        }
    }

    // MARK: - 渐进式加载

    /// 首次展示用的预览图。尺寸由调用方按窗口和屏幕缩放决定。
    static func preview(at url: URL, maxPixelSize: Int) -> CGImage? {
        decode(at: url, maxPixelSize: maxPixelSize)
    }

    /// 网格/缩略图条使用的小图；优先读磁盘缓存。
    static func thumbnail(at url: URL, maxPixelSize: Int) -> CGImage? {
        decode(at: url, maxPixelSize: maxPixelSize)
    }

    static func thumbnailAsync(
        at url: URL,
        maxPixelSize: Int,
        priority: TaskPriority = .utility
    ) async -> CGImage? {
        let key = cacheKey(for: url, maxPixelSize: maxPixelSize)
        if let cached = await ThumbnailDiskCache.shared.image(for: key) {
            imageCache.insert(cached, forKey: key)
            return cached
        }
        guard let image = await decodeAsync(at: url, maxPixelSize: maxPixelSize, priority: priority) else {
            return nil
        }
        if let data = ThumbnailDiskCache.pngData(for: image) {
            await ThumbnailDiskCache.shared.store(data, for: key)
        }
        return image
    }

    /// 用户放大到 100% 以上时按需解码的原图；超大图按保护阈值降采样。
    static func fullImage(at url: URL) -> CGImage? {
        guard let dimensions = pixelDimensions(at: url) else { return nil }
        let maxPixelSize = ImageDecodePolicy.maxPixelSize(
            width: dimensions.width,
            height: dimensions.height
        )
        let key = imageKey(for: url, maxPixelSize: maxPixelSize)
        let image = decode(at: url, maxPixelSize: maxPixelSize)
        if image != nil {
            rememberFullKey(key, for: url)
        }
        return image
    }

    /// 在后台线程解码，支持调用方取消；取消后结果会被丢弃。
    static func decodeAsync(
        at url: URL,
        maxPixelSize: Int,
        priority: TaskPriority = .userInitiated
    ) async -> CGImage? {
        let task = Task.detached(priority: priority) { () -> CGImage? in
            guard !Task.isCancelled else { return nil }
            return decode(at: url, maxPixelSize: maxPixelSize)
        }
        return await withTaskCancellationHandler(
            operation: { await task.value },
            onCancel: { task.cancel() }
        )
    }

    /// 在后台线程解码原图，支持调用方取消。
    static func fullImageAsync(at url: URL, priority: TaskPriority = .userInitiated) async -> CGImage? {
        let task = Task.detached(priority: priority) { () -> CGImage? in
            guard !Task.isCancelled else { return nil }
            return fullImage(at: url)
        }
        return await withTaskCancellationHandler(
            operation: { await task.value },
            onCancel: { task.cancel() }
        )
    }

    // MARK: - 元数据

    static func metadata(at url: URL) -> ImageMetadata {
        let key = metadataKey(for: url)
        if let cached = metadataCache.object(forKey: key as NSString) {
            return cached.value
        }
        let value = readMetadata(at: url)
        metadataCache.setObject(MetadataBox(value), forKey: key as NSString, cost: 1)
        return value
    }

    static func clearCaches() {
        imageCache.removeAll()
        metadataCache.removeAllObjects()
        fullKeyLock.lock()
        fullImageKeys.removeAll()
        fullKeyLock.unlock()
    }

    /// 切图后淘汰上一张的原图缓存，避免多张高分辨率图片同时驻留内存。
    /// 优先使用解码时记录的 key，不在主线程读取文件头。
    static func evictFullImage(at url: URL) {
        let path = url.standardizedFileURL.path
        fullKeyLock.lock()
        let key = fullImageKeys.removeValue(forKey: path)
        fullKeyLock.unlock()
        if let key {
            imageCache.remove(forKey: key)
            return
        }

        // 没有记录时退到后台补算，避免慢速磁盘卡住主线程。
        Task.detached(priority: .utility) {
            guard let maxDimension = pixelSize(at: url) else { return }
            imageCache.remove(forKey: imageKey(for: url, maxPixelSize: maxDimension))
        }
    }

    private static func rememberFullKey(_ key: String, for url: URL) {
        fullKeyLock.lock()
        fullImageKeys[url.standardizedFileURL.path] = key
        fullKeyLock.unlock()
    }

    // MARK: - 内部实现

    private static func decode(at url: URL, maxPixelSize: Int) -> CGImage? {
        let key = imageKey(for: url, maxPixelSize: maxPixelSize)
        if let cached = imageCache.image(forKey: key) {
            return cached
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        // ImageIO 在生成缩略图时会应用 EXIF 方向变换。
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        imageCache.insert(image, forKey: key)
        return image
    }

    static func cacheKey(for url: URL, maxPixelSize: Int) -> String {
        imageKey(for: url, maxPixelSize: maxPixelSize)
    }

    private static func imageKey(for url: URL, maxPixelSize: Int) -> String {
        "\(fileSignature(for: url))|\(maxPixelSize)"
    }

    private static func metadataKey(for url: URL) -> String {
        "\(fileSignature(for: url))|metadata"
    }

    /// 把修改时间纳入缓存键，文件被外部替换后不会拿到旧图。
    private static func fileSignature(for url: URL) -> String {
        let path = url.standardizedFileURL.path
        let stamp = (try? url.resourceValues(forKeys: [.contentModificationDateKey])
            .contentModificationDate?.timeIntervalSince1970) ?? 0
        return "\(path)|\(stamp)"
    }

    private static func pixelDimensions(at url: URL) -> (width: Int, height: Int)? {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return nil }

        let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        guard width > 0, height > 0 else { return nil }
        return (width, height)
    }

    private static func pixelSize(at url: URL) -> Int? {
        guard let dimensions = pixelDimensions(at: url) else { return nil }
        return max(dimensions.width, dimensions.height)
    }

    private static func readMetadata(at url: URL) -> ImageMetadata {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return .empty }

        let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let colorSpace = properties[kCGImagePropertyColorModel] as? String ?? "—"
        let type = CGImageSourceGetType(source) as String? ?? url.pathExtension.uppercased()

        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let date = exif?[kCGImagePropertyExifDateTimeOriginal] as? String ?? "—"
        let make = tiff?[kCGImagePropertyTIFFMake] as? String ?? ""
        let model = tiff?[kCGImagePropertyTIFFModel] as? String ?? ""
        let camera = [make, model].filter { !$0.isEmpty }.joined(separator: " ")

        return ImageMetadata(
            pixelWidth: width,
            pixelHeight: height,
            format: UTType(type)?.localizedDescription ?? url.pathExtension.uppercased(),
            colorSpace: colorSpace,
            creationDate: date,
            camera: camera.isEmpty ? "—" : camera
        )
    }
}
