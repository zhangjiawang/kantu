import CoreGraphics
import Foundation

/// RGB 直方图数据：每个通道 256 个桶，计数归一化到 0–1。
struct HistogramData {
    var red = [CGFloat](repeating: 0, count: 256)
    var green = [CGFloat](repeating: 0, count: 256)
    var blue = [CGFloat](repeating: 0, count: 256)
    var luminance = [CGFloat](repeating: 0, count: 256)

    /// 绘制用：三个通道取各桶最大值做归一化缩放。
    var peak: CGFloat {
        var maxValue: CGFloat = 1
        for i in 0..<256 {
            maxValue = max(maxValue, red[i], green[i], blue[i], luminance[i])
        }
        return maxValue
    }
}

/// 从图片采样计算直方图。为控制开销，固定采样到最长边 256px。
enum ImageHistogram {
    static func compute(for image: CGImage) -> HistogramData? {
        let maxSide = 256
        let width = min(image.width, maxSide)
        let height = min(image.height, maxSide)
        let bytesPerRow = width * 4
        var bytes = [UInt8](repeating: 0, count: bytesPerRow * height)
        guard let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var data = HistogramData()
        let total = CGFloat(width * height)
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let r = Int(bytes[i])
            let g = Int(bytes[i + 1])
            let b = Int(bytes[i + 2])
            data.red[r] += 1
            data.green[g] += 1
            data.blue[b] += 1
            let luma = (77 * r + 150 * g + 29 * b) / 256
            data.luminance[luma] += 1
        }
        for i in 0..<256 {
            data.red[i] /= total
            data.green[i] /= total
            data.blue[i] /= total
            data.luminance[i] /= total
        }
        return data
    }
}
