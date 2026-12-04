import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct ImageEditState: Equatable {
    /// 顺时针旋转 90° 的次数，0–3。
    var rotationQuarterTurns = 0
    var flipHorizontal = false
    var flipVertical = false
    /// 在旋转/翻转后的图像坐标系中裁剪，归一化到 0–1，原点在左上角。
    var cropRect: CGRect?

    var isIdentity: Bool {
        rotationQuarterTurns % 4 == 0
            && !flipHorizontal
            && !flipVertical
            && cropRect == nil
    }
}

enum ImageEditor {
    static func render(_ image: CGImage, state: ImageEditState) -> CGImage? {
        var result: CGImage? = image

        if state.rotationQuarterTurns % 4 != 0 || state.flipHorizontal || state.flipVertical {
            result = transformed(
                image,
                rotationQuarterTurns: state.rotationQuarterTurns,
                flipHorizontal: state.flipHorizontal,
                flipVertical: state.flipVertical
            )
        }

        if let cropRect = state.cropRect, let source = result {
            result = cropped(source, normalizedRect: cropRect)
        }

        return result
    }

    /// 旋转与翻转。翻转作用在“旋转后”的显示坐标系上，符合用户看到的水平/垂直方向。
    static func transformed(
        _ image: CGImage,
        rotationQuarterTurns: Int,
        flipHorizontal: Bool,
        flipVertical: Bool
    ) -> CGImage? {
        let turns = ((rotationQuarterTurns % 4) + 4) % 4
        let swapped = turns % 2 == 1
        let width = swapped ? image.height : image.width
        let height = swapped ? image.width : image.height
        guard width > 0, height > 0 else { return nil }

        guard let context = makeContext(width: width, height: height, source: image) else {
            return nil
        }

        context.interpolationQuality = .high
        context.translateBy(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
        if flipHorizontal {
            context.scaleBy(x: -1, y: 1)
        }
        if flipVertical {
            context.scaleBy(x: 1, y: -1)
        }
        switch turns {
        case 1: context.rotate(by: -.pi / 2)
        case 2: context.rotate(by: .pi)
        case 3: context.rotate(by: .pi / 2)
        default: break
        }
        context.draw(
            image,
            in: CGRect(
                x: -CGFloat(image.width) / 2,
                y: -CGFloat(image.height) / 2,
                width: CGFloat(image.width),
                height: CGFloat(image.height)
            )
        )
        return context.makeImage()
    }

    /// 尽量保留源图位深与 RGB 色彩空间；CMYK/灰度/索引色等转换到 RGB 工作空间。
    private static func makeContext(width: Int, height: Int, source: CGImage) -> CGContext? {
        let sourceBits = source.bitsPerComponent
        let supportedBits = sourceBits == 8 || sourceBits == 16

        // RGB 图优先保留原始 ICC 与位深，避免 Display P3 / 广色域被降级。
        if supportedBits,
           let colorSpace = source.colorSpace,
           colorSpace.model == .rgb,
           let context = CGContext(
               data: nil,
               width: width,
               height: height,
               bitsPerComponent: sourceBits,
               bytesPerRow: 0,
               space: colorSpace,
               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
           ) {
            return context
        }

        // 16-bit 灰度/CMYK 等转换到 16-bit RGB，保留更多色调层次。
        let workingBits = sourceBits > 8 ? 16 : 8
        let workingSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        if let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: workingBits,
            bytesPerRow: 0,
            space: workingSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) {
            return context
        }

        // 最后的 8-bit 设备 RGB 兜底，避免个别 ICC 配置让 CGContext 创建失败。
        return CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    static func cropped(_ image: CGImage, normalizedRect rect: CGRect) -> CGImage? {
        let clamped = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard clamped.width > 0, clamped.height > 0 else { return nil }

        let pixelRect = CGRect(
            x: (clamped.minX * CGFloat(image.width)).rounded(),
            y: (clamped.minY * CGFloat(image.height)).rounded(),
            width: (clamped.width * CGFloat(image.width)).rounded(),
            height: (clamped.height * CGFloat(image.height)).rounded()
        ).integral
        guard pixelRect.width >= 1, pixelRect.height >= 1 else { return nil }

        return image.cropping(to: pixelRect)
    }

    static func write(
        _ image: CGImage,
        to url: URL,
        type: UTType,
        quality: Double = 0.9,
        sourceURL: URL? = nil
    ) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            type.identifier as CFString,
            1,
            nil
        ) else {
            throw exportError("无法创建导出文件，可能是格式不受支持。")
        }

        var properties = exportProperties(from: sourceURL)
        if type.conforms(to: .jpeg) || type.conforms(to: .heic) || type.conforms(to: .webP) {
            properties[kCGImageDestinationLossyCompressionQuality] = quality
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw exportError("写入图片失败。")
        }
    }

    /// 复制 EXIF / GPS / TIFF / DPI，并清除会与旋转后像素冲突的方向和尺寸字段。
    private static func exportProperties(from sourceURL: URL?) -> [CFString: Any] {
        var result: [CFString: Any] = [kCGImagePropertyOrientation: 1]
        guard
            let sourceURL,
            let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return result }

        let dictionaries: [CFString] = [
            kCGImagePropertyExifDictionary,
            kCGImagePropertyGPSDictionary,
            kCGImagePropertyTIFFDictionary
        ]
        for key in dictionaries {
            guard var dictionary = properties[key] as? [String: Any] else { continue }
            dictionary.removeValue(forKey: "Orientation")
            dictionary.removeValue(forKey: "PixelXDimension")
            dictionary.removeValue(forKey: "PixelYDimension")
            result[key] = dictionary
        }

        for key in [kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight] {
            if let value = properties[key] {
                result[key] = value
            }
        }
        return result
    }

    static func exportError(_ message: String) -> NSError {
        NSError(domain: "TuYue.ImageEditor", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
