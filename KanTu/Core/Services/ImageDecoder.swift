import Foundation
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics
import CoreImage

struct ImageMetadata {
    let pixelWidth: Int
    let pixelHeight: Int
    let format: String
    let colorSpace: String
    let creationDate: String
    let camera: String
    let lens: String
    let exposure: String
    let aperture: String
    let iso: String
    let focalLength: String
    let gps: String

    static let empty = ImageMetadata(
        pixelWidth: 0,
        pixelHeight: 0,
        format: "—",
        colorSpace: "—",
        creationDate: "—",
        camera: "—",
        lens: "—",
        exposure: "—",
        aperture: "—",
        iso: "—",
        focalLength: "—",
        gps: "—"
    )
}

enum ImageDecoder {
    private static let imageCache = ImageCache.shared
    private static let metadataCache = NSCache<NSString, MetadataBox>()
    private static let orientedSizeCache = NSCache<NSString, SizeBox>()
    private static let fullKeyLock = NSLock()
    private static var fullImageKeys: [String: String] = [:]
    private static let roiContext = CIContext(options: [.cacheIntermediates: false])

    private final class MetadataBox {
        let value: ImageMetadata

        init(_ value: ImageMetadata) {
            self.value = value
        }
    }

    private final class SizeBox {
        let value: CGSize

        init(_ value: CGSize) {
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

    /// 按归一化区域解码原图局部，用于超大图浏览时的 ROI 高清层。
    static func roiAsync(
        at url: URL,
        normalizedRect: CGRect,
        priority: TaskPriority = .userInitiated
    ) async -> (image: CGImage, rect: CGRect)? {
        let task = Task.detached(priority: priority) { () -> (CGImage, CGRect)? in
            guard !Task.isCancelled else { return nil }
            guard let ciImage = CIImage(
                contentsOf: url,
                options: [.applyOrientationProperty: true]
            ) else { return nil }

            let extent = ciImage.extent
            guard extent.width > 0, extent.height > 0 else { return nil }
            let clamped = normalizedRect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard clamped.width > 0, clamped.height > 0 else { return nil }

            let pixelRect = CGRect(
                x: (clamped.minX * extent.width).rounded(.down),
                y: (clamped.minY * extent.height).rounded(.down),
                width: max(1, (clamped.width * extent.width).rounded(.down)),
                height: max(1, (clamped.height * extent.height).rounded(.down))
            ).intersection(extent)
            guard pixelRect.width >= 1, pixelRect.height >= 1 else { return nil }

            // Core Image 原点在左下，归一化矩形原点在左上。
            let ciRect = CGRect(
                x: pixelRect.minX,
                y: extent.height - pixelRect.maxY,
                width: pixelRect.width,
                height: pixelRect.height
            )
            let cropped = ciImage.cropped(to: ciRect)
            let colorSpace = ciImage.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)
            guard let image = roiContext.createCGImage(
                cropped,
                from: ciRect,
                format: .RGBA8,
                colorSpace: colorSpace
            ) else { return nil }

            return (image, CGRect(
                x: pixelRect.minX / extent.width,
                y: pixelRect.minY / extent.height,
                width: pixelRect.width / extent.width,
                height: pixelRect.height / extent.height
            ))
        }
        return await withTaskCancellationHandler(
            operation: { await task.value },
            onCancel: { task.cancel() }
        )
    }

    /// 应用 EXIF 方向后的像素尺寸。
    static func orientedPixelSize(at url: URL) -> CGSize? {
        let key = "\(fileSignature(for: url))|orientedSize"
        if let cached = orientedSizeCache.object(forKey: key as NSString) {
            return cached.value
        }
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return nil }
        let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        guard width > 0, height > 0 else { return nil }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let swapped = [5, 6, 7, 8].contains(orientation)
        let value = CGSize(width: swapped ? height : width, height: swapped ? width : height)
        orientedSizeCache.setObject(SizeBox(value), forKey: key as NSString, cost: 1)
        return value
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
        orientedSizeCache.removeAllObjects()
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

        let lens = Self.formatLens(exif)
        let exposure = Self.formatExposure(exif)
        let aperture = Self.formatAperture(exif)
        let iso = Self.formatISO(exif)
        let focalLength = Self.formatFocalLength(exif)
        let gps = Self.formatGPS(properties[kCGImagePropertyGPSDictionary] as? [CFString: Any])

        return ImageMetadata(
            pixelWidth: width,
            pixelHeight: height,
            format: UTType(type)?.localizedDescription ?? url.pathExtension.uppercased(),
            colorSpace: colorSpace,
            creationDate: date,
            camera: camera.isEmpty ? "—" : camera,
            lens: lens,
            exposure: exposure,
            aperture: aperture,
            iso: iso,
            focalLength: focalLength,
            gps: gps
        )
    }

    private static func formatLens(_ exif: [CFString: Any]?) -> String {
        let lens = (exif?[kCGImagePropertyExifLensModel] as? String) ?? ""
        return lens.isEmpty ? "—" : lens
    }

    private static func formatExposure(_ exif: [CFString: Any]?) -> String {
        guard let value = (exif?[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue, value > 0 else { return "—" }
        if value >= 1 { return "\(String(format: "%.1f", value)) s" }
        return "1/\(Int((1 / value).rounded())) s"
    }

    private static func formatAperture(_ exif: [CFString: Any]?) -> String {
        guard let value = (exif?[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue, value > 0 else { return "—" }
        return "f/\(String(format: "%.1f", value))"
    }

    private static func formatISO(_ exif: [CFString: Any]?) -> String {
        guard let value = exif?[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber], let first = value.first else { return "—" }
        return "ISO \(first.intValue)"
    }

    private static func formatFocalLength(_ exif: [CFString: Any]?) -> String {
        guard let value = (exif?[kCGImagePropertyExifFocalLength] as? NSNumber)?.doubleValue, value > 0 else { return "—" }
        return "\(String(format: "%.0f", value)) mm"
    }

    private static func formatGPS(_ gps: [CFString: Any]?) -> String {
        guard let gps,
              let lat = gps[kCGImagePropertyGPSLatitude] as? NSNumber,
              let latRef = gps[kCGImagePropertyGPSLatitudeRef] as? String,
              let lon = gps[kCGImagePropertyGPSLongitude] as? NSNumber,
              let lonRef = gps[kCGImagePropertyGPSLongitudeRef] as? String
        else { return "—" }
        return String(format: "%.5f° %@, %.5f° %@", lat.doubleValue, latRef, lon.doubleValue, lonRef)
    }
}
