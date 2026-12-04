import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// 动图元数据。只包含轻量信息，不持有任何帧位图。
struct AnimationInfo: Equatable, Sendable {
    let url: URL
    let frameCount: Int
    let durations: [TimeInterval]
    /// 0 表示无限循环。
    let loopCount: Int
    /// 应用方向后的画布像素尺寸。
    let pixelSize: CGSize
    let typeIdentifier: String

    var typeDescription: String {
        UTType(typeIdentifier)?.localizedDescription ?? typeIdentifier
    }
}

/// 动图帧预算：单帧 ≤10MiB、帧缓存 ≤20MiB，槽位 2~3 个。
enum AnimationFrameBudget {
    static let ringBudgetBytes = 20 * 1024 * 1024
    static let singleFrameBudgetBytes = 10 * 1024 * 1024
    static let allFrameBudgetBytes = 16 * 1024 * 1024
    static let maxAllFrameCount = 240
    static let stillFramePixelBudget = 16_000_000
    static let minimumSlots = 2
    static let maximumSlots = 3

    /// 兼顾显示尺寸与单帧预算，返回解码目标的最长边。
    static func targetLongestSide(canvas: CGSize, displayLongestSide: CGFloat) -> Int {
        let width = max(canvas.width, 1)
        let height = max(canvas.height, 1)
        let sourceLongest = max(width, height)

        let display = displayLongestSide > 0 ? displayLongestSide.rounded(.up) : sourceLongest
        let desired = max(1, min(sourceLongest, display))

        let maxPixels = Double(singleFrameBudgetBytes) / 4
        let scale = min(1, sqrt(maxPixels / Double(width * height)))
        let budgetedLongest = (sourceLongest * scale).rounded(.down)

        return max(1, Int(min(desired, budgetedLongest)))
    }

    static func estimatedFrameBytes(canvas: CGSize, targetLongestSide: Int) -> Int {
        let longest = max(canvas.width, canvas.height, 1)
        let scale = CGFloat(targetLongestSide) / longest
        let width = max(1, (canvas.width * scale).rounded())
        let height = max(1, (canvas.height * scale).rounded())
        return Int(width * height) * 4
    }

    static func slotCount(frameBytes: Int) -> Int {
        let slots = ringBudgetBytes / max(frameBytes, 1)
        return max(minimumSlots, min(maximumSlots, slots))
    }

    static func shouldCacheAllFrames(frameCount: Int, frameBytes: Int) -> Bool {
        guard frameCount > 1, frameCount <= maxAllFrameCount, frameBytes > 0 else {
            return false
        }
        return frameBytes * frameCount <= allFrameBudgetBytes
    }

    /// 放大暂停时解码当前帧；允许单帧占用比播放缓存更多内存。
    static func stillTargetLongestSide(canvas: CGSize) -> Int {
        let width = max(canvas.width, 1)
        let height = max(canvas.height, 1)
        let longest = max(width, height)
        let pixels = Double(width * height)
        let scale = min(1, sqrt(Double(stillFramePixelBudget) / pixels))
        return max(1, Int((longest * scale).rounded(.down)))
    }
}

/// 读取动图元数据、按目标尺寸解码单帧。
///
/// 夹具验证结论（macOS 15+，GIF/APNG/WebP）：
/// `CGImageSourceCreateThumbnailAtIndex` 返回的是**已合成画布帧**，与 Pillow 真值一致，
/// 因此不需要自建 disposal/blend 合成器。
enum AnimationDecoder {
    /// 读取元数据；非动图返回 nil。只读文件头，不解码帧。
    static func info(at url: URL) -> AnimationInfo? {
        guard
            let source = CGImageSourceCreateWithURL(
                url as CFURL,
                [kCGImageSourceShouldCache: false] as CFDictionary
            ),
            CGImageSourceGetCount(source) > 1,
            let firstProperties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        else { return nil }

        let frameCount = CGImageSourceGetCount(source)
        let typeIdentifier = CGImageSourceGetType(source) as String? ?? url.pathExtension
        // 只把 GIF / APNG / WebP 视为动图，避免多页 TIFF 等被误播放。
        let supportedTypes: Set<String> = [
            "com.compuserve.gif",
            "public.png",
            "org.webmproject.webp"
        ]
        guard supportedTypes.contains(typeIdentifier) else { return nil }

        let width = (firstProperties[kCGImagePropertyPixelWidth as String] as? NSNumber)?.intValue ?? 0
        let height = (firstProperties[kCGImagePropertyPixelHeight as String] as? NSNumber)?.intValue ?? 0
        guard width > 0, height > 0 else { return nil }

        let orientation = (firstProperties[kCGImagePropertyOrientation as String] as? NSNumber)?.intValue ?? 1
        let swapped = [5, 6, 7, 8].contains(orientation)
        let pixelSize = CGSize(
            width: swapped ? height : width,
            height: swapped ? width : height
        )

        let container = CGImageSourceCopyProperties(source, nil) as? [String: Any] ?? [:]
        let loopCount = readLoopCount(from: container)

        var durations: [TimeInterval] = []
        durations.reserveCapacity(frameCount)
        for index in 0..<frameCount {
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any] ?? [:]
            durations.append(normalizedDelay(readDelay(from: properties)))
        }

        return AnimationInfo(
            url: url,
            frameCount: frameCount,
            durations: durations,
            loopCount: loopCount,
            pixelSize: pixelSize,
            typeIdentifier: typeIdentifier
        )
    }

    private static func readLoopCount(from container: [String: Any]) -> Int {
        let dictionaries: [(String, String)] = [
            (kCGImagePropertyGIFDictionary as String, kCGImagePropertyGIFLoopCount as String),
            (kCGImagePropertyPNGDictionary as String, kCGImagePropertyAPNGLoopCount as String),
            (kCGImagePropertyWebPDictionary as String, kCGImagePropertyWebPLoopCount as String)
        ]
        for (dictionaryKey, loopKey) in dictionaries {
            if let dictionary = container[dictionaryKey] as? [String: Any],
               let value = dictionary[loopKey] as? NSNumber {
                return value.intValue
            }
        }
        return 0
    }

    private static func readDelay(from properties: [String: Any]) -> TimeInterval? {
        let candidates: [(String, String, String)] = [
            (
                kCGImagePropertyGIFDictionary as String,
                kCGImagePropertyGIFUnclampedDelayTime as String,
                kCGImagePropertyGIFDelayTime as String
            ),
            (
                kCGImagePropertyPNGDictionary as String,
                kCGImagePropertyAPNGUnclampedDelayTime as String,
                kCGImagePropertyAPNGDelayTime as String
            ),
            (
                kCGImagePropertyWebPDictionary as String,
                kCGImagePropertyWebPUnclampedDelayTime as String,
                kCGImagePropertyWebPDelayTime as String
            )
        ]
        for (dictionaryKey, unclampedKey, clampedKey) in candidates {
            guard let dictionary = properties[dictionaryKey] as? [String: Any] else { continue }
            if let value = dictionary[unclampedKey] as? NSNumber, value.doubleValue > 0 {
                return value.doubleValue
            }
            if let value = dictionary[clampedKey] as? NSNumber, value.doubleValue > 0 {
                return value.doubleValue
            }
        }
        return nil
    }

    private static func normalizedDelay(_ delay: TimeInterval?) -> TimeInterval {
        guard let delay, delay > 0.01 else { return 0.1 }
        return min(max(delay, 0.02), 5.0)
    }
}

/// 串行解帧器。复用同一个 `CGImageSource`，避免每帧重新解析文件头。
actor AnimationFrameDecoder {
    private var cachedSignature: String?
    private var cachedSource: CGImageSource?

    func frame(at url: URL, index: Int, targetPixelSize: Int) -> CGImage? {
        autoreleasepool {
            guard let source = source(for: url) else { return nil }
            let count = CGImageSourceGetCount(source)
            guard index >= 0, index < count else { return nil }

            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(1, targetPixelSize),
                kCGImageSourceShouldCache: false,
                kCGImageSourceShouldCacheImmediately: true
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
        }
    }

    func invalidate() {
        cachedSource = nil
        cachedSignature = nil
    }

    private func source(for url: URL) -> CGImageSource? {
        let stamp = (try? url.resourceValues(forKeys: [.contentModificationDateKey])
            .contentModificationDate?.timeIntervalSince1970) ?? 0
        let signature = "\(url.standardizedFileURL.path)|\(stamp)"

        if signature != cachedSignature {
            cachedSignature = signature
            cachedSource = CGImageSourceCreateWithURL(
                url as CFURL,
                [kCGImageSourceShouldCache: false] as CFDictionary
            )
        }
        return cachedSource
    }
}
