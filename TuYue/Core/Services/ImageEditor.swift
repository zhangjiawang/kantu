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

        let colorSpace = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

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

    static func write(_ image: CGImage, to url: URL, type: UTType, quality: Double = 0.9) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            type.identifier as CFString,
            1,
            nil
        ) else {
            throw exportError("无法创建导出文件，可能是格式不受支持。")
        }

        var properties: [CFString: Any] = [:]
        if type.conforms(to: .jpeg) || type.conforms(to: .heic) || type.conforms(to: .webP) {
            properties[kCGImageDestinationLossyCompressionQuality] = quality
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw exportError("写入图片失败。")
        }
    }

    static func exportError(_ message: String) -> NSError {
        NSError(domain: "TuYue.ImageEditor", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
