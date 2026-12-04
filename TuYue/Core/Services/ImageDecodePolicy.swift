import Foundation

/// 超大图保护阈值。超过后按比例降采样，避免一次性全量解码把内存打满。
enum ImageDecodePolicy {
    /// 原图解码的最大像素数（6400 万）。
    static let maxFullResolutionPixels = 64_000_000
    /// 单边上限，避免极端长图超过 CoreGraphics/图层纹理限制。
    static let maxFullResolutionDimension = 16_384
    /// 浏览模式 ROI 的位图上限（约 24MP），只解可见区域。
    static let maxROIPixels = 24_000_000

    static var thresholdDescription: String {
        "6400 万像素 / 单边 16384"
    }

    static func needsROI(width: Int, height: Int) -> Bool {
        guard width > 0, height > 0 else { return false }
        return width * height > maxFullResolutionPixels
            || max(width, height) > maxFullResolutionDimension
    }

    /// 返回 ImageIO 应使用的最大边长；小图保持原尺寸。
    static func maxPixelSize(width: Int, height: Int) -> Int {
        guard width > 0, height > 0 else { return 1 }
        let longest = max(width, height)
        let pixelCount = Double(width) * Double(height)
        var target = Double(longest)

        if pixelCount > Double(maxFullResolutionPixels) {
            target *= sqrt(Double(maxFullResolutionPixels) / pixelCount)
        }
        target = min(target, Double(maxFullResolutionDimension))
        return max(1, Int(target.rounded(.down)))
    }
}
