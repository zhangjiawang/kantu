import Foundation

/// 超大图保护阈值。默认整图解码按物理内存预算；ROI 模式使用更保守的阈值。
enum ImageDecodePolicy {
    /// ROI 模式的触发阈值（6400 万像素 / 单边 16384）。
    static let roiPixelThreshold = 64_000_000
    static let roiDimensionThreshold = 16_384
    /// 整图解码的绝对单边上限，避免极端长图超过可绘制范围。
    static let maxFullResolutionDimension = 65_536
    /// 浏览模式 ROI 的位图上限（约 24MP），只解可见区域。
    static let maxROIPixels = 24_000_000

    /// 整图解码预算：按机器内存给出约 4 字节/像素的余量。
    static var fullResolutionBudgetPixels: Int {
        let ram = ProcessInfo.processInfo.physicalMemory
        switch ram {
        case ..<(12 * 1024 * 1024 * 1024): return 48_000_000
        case ..<(24 * 1024 * 1024 * 1024): return 80_000_000
        case ..<(48 * 1024 * 1024 * 1024): return 120_000_000
        default: return 200_000_000
        }
    }

    static var fullResolutionDescription: String {
        "\(fullResolutionBudgetPixels / 1_000_000) MP / 单边 \(maxFullResolutionDimension)"
    }

    static func needsROI(width: Int, height: Int) -> Bool {
        guard width > 0, height > 0 else { return false }
        return width * height > roiPixelThreshold
            || max(width, height) > roiDimensionThreshold
    }

    /// 返回整图解码应使用的最大边长；超过内存预算才降采样。
    static func maxPixelSize(
        width: Int,
        height: Int,
        budgetPixels: Int = fullResolutionBudgetPixels,
        maxDimension: Int = maxFullResolutionDimension
    ) -> Int {
        guard width > 0, height > 0 else { return 1 }
        let longest = max(width, height)
        let pixelCount = Double(width) * Double(height)
        var target = Double(longest)

        if pixelCount > Double(budgetPixels) {
            target *= sqrt(Double(budgetPixels) / pixelCount)
        }
        target = min(target, Double(maxDimension))
        return max(1, Int(target.rounded(.down)))
    }
}
