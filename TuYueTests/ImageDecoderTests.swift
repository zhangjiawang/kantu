import XCTest
import Foundation
@testable import TuYue

final class ImageDecoderTests: XCTestCase {
    func testCacheKeyIncludesModificationDate() throws {
        let url = TestSupport.temporaryURL(extension: "png")
        defer { try? FileManager.default.removeItem(at: url) }
        let image = try XCTUnwrap(TestSupport.makeRGBImage())
        try TestSupport.write(image, to: url, type: .png)

        let first = ImageDecoder.cacheKey(for: url, maxPixelSize: 512)
        XCTAssertEqual(first, ImageDecoder.cacheKey(for: url, maxPixelSize: 512))

        let later = Date().addingTimeInterval(10)
        try FileManager.default.setAttributes([.modificationDate: later], ofItemAtPath: url.path)
        let updatedURL = URL(fileURLWithPath: url.path)
        let second = ImageDecoder.cacheKey(for: updatedURL, maxPixelSize: 512)
        XCTAssertNotEqual(first, second)
    }

    func testFullImageKeeps16BitDepth() throws {
        let url = TestSupport.temporaryURL(extension: "png")
        defer { try? FileManager.default.removeItem(at: url) }
        let image = try XCTUnwrap(TestSupport.makeRGBImage(bits: 16))
        try TestSupport.write(image, to: url, type: .png)

        let full = try XCTUnwrap(ImageDecoder.fullImage(at: url))
        XCTAssertEqual(full.bitsPerComponent, 16)
        XCTAssertEqual(full.colorSpace?.model, .rgb)
    }

    func testROIDecodesVisibleRegionAtFullResolution() async throws {
        let url = TestSupport.temporaryURL(extension: "png")
        defer { try? FileManager.default.removeItem(at: url) }

        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: 200,
            height: 100,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        context.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
        context.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        try TestSupport.write(try XCTUnwrap(context.makeImage()), to: url, type: .png)

        let result = await ImageDecoder.roiAsync(
            at: url,
            normalizedRect: CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        )
        let image = try XCTUnwrap(result?.image)
        XCTAssertEqual(image.width, 100)
        XCTAssertEqual(image.height, 100)
        let rect = try XCTUnwrap(result?.rect)
        XCTAssertEqual(rect.minX, 0.5, accuracy: 0.01)

        let sample = try XCTUnwrap(CGContext(
            data: nil,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        sample.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let pixel = sample.data!.assumingMemoryBound(to: UInt8.self)
        XCTAssertGreaterThan(pixel[1], pixel[0])
    }

    func testROIReturnsTopLeftNormalizedRect() async throws {
        let url = TestSupport.temporaryURL(extension: "png")
        defer { try? FileManager.default.removeItem(at: url) }
        try TestSupport.write(try XCTUnwrap(TestSupport.makeRGBImage(width: 200, height: 100)), to: url, type: .png)

        let result = await ImageDecoder.roiAsync(
            at: url,
            normalizedRect: CGRect(x: 0, y: 0.1, width: 1, height: 0.2)
        )
        let image = try XCTUnwrap(result?.image)
        let rect = try XCTUnwrap(result?.rect)
        XCTAssertEqual(image.width, 200)
        XCTAssertEqual(image.height, 20)
        XCTAssertEqual(rect.minY, 0.1, accuracy: 0.02)
    }

    func testCacheKeySeparatesPixelSizes() throws {
        let url = TestSupport.temporaryURL(extension: "png")
        defer { try? FileManager.default.removeItem(at: url) }
        let image = try XCTUnwrap(TestSupport.makeRGBImage())
        try TestSupport.write(image, to: url, type: .png)

        XCTAssertNotEqual(
            ImageDecoder.cacheKey(for: url, maxPixelSize: 512),
            ImageDecoder.cacheKey(for: url, maxPixelSize: 1024)
        )
    }
}
