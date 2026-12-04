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
