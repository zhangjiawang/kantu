import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum TestSupport {
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    static let p3 = CGColorSpace(name: CGColorSpace.displayP3)!

    static func makeRGBImage(
        width: Int = 64,
        height: Int = 48,
        bits: Int = 8,
        colorSpace: CGColorSpace = srgb
    ) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: bits,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 0.9, green: 0.3, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
        return context.makeImage()
    }

    static func makeGrayImage(width: Int = 64, height: Int = 48, bits: Int = 16) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: bits,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.setFillColor(gray: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    static func makeCMYKImage(width: Int = 64, height: Int = 48) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceCMYK(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.setFillColor(cyan: 0, magenta: 0.5, yellow: 0.8, black: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    static func write(
        _ image: CGImage,
        to url: URL,
        type: UTType,
        properties: [CFString: Any] = [:]
    ) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            type.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(domain: "TestSupport", code: 1, userInfo: [NSLocalizedDescriptionKey: "destination"])
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "TestSupport", code: 2, userInfo: [NSLocalizedDescriptionKey: "finalize"])
        }
    }

    static func image(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func properties(at url: URL) -> [CFString: Any] {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return [:] }
        return properties
    }

    static func temporaryURL(extension ext: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("tuyue-tests-\(UUID().uuidString).\(ext)")
    }

    static func metadataJPEG(at url: URL) throws {
        let image = try XCTUnwrap(makeRGBImage())
        let exif: [String: Any] = [
            "DateTimeOriginal": "2026:12:04 10:00:00",
            "PixelXDimension": 64,
            "PixelYDimension": 48,
            "Orientation": 6
        ]
        let gps: [String: Any] = [
            "Latitude": 31.23,
            "LatitudeRef": "N",
            "Longitude": 121.47,
            "LongitudeRef": "E"
        ]
        let tiff: [String: Any] = [
            "Make": "TuYueCam",
            "Model": "Test-1",
            "Orientation": 6
        ]
        try write(image, to: url, type: .jpeg, properties: [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyExifDictionary: exif,
            kCGImagePropertyGPSDictionary: gps,
            kCGImagePropertyTIFFDictionary: tiff,
            kCGImagePropertyDPIWidth: 300,
            kCGImagePropertyDPIHeight: 300
        ])
    }

    static func XCTUnwrap<T>(_ value: T?) throws -> T {
        guard let value else {
            throw NSError(domain: "TestSupport", code: 3, userInfo: [NSLocalizedDescriptionKey: "unexpected nil"])
        }
        return value
    }
}
