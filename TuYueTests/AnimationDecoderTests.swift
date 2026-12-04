import XCTest
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import TuYue

final class AnimationDecoderTests: XCTestCase {
    // MARK: - 元数据

    func testGIFMetadata() throws {
        let url = TestSupport.temporaryURL(extension: "gif")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeAnimatedGIF(to: url, frameCount: 3, delay: 0.1, loop: 0)

        let info = try XCTUnwrap(AnimationDecoder.info(at: url))
        XCTAssertEqual(info.frameCount, 3)
        XCTAssertEqual(info.loopCount, 0)
        XCTAssertEqual(info.pixelSize, CGSize(width: 32, height: 24))
        XCTAssertEqual(info.durations.count, 3)
        for duration in info.durations {
            XCTAssertEqual(duration, 0.1, accuracy: 0.02)
        }
        XCTAssertTrue(info.typeIdentifier.contains("gif"))
    }

    func testAPNGMetadata() throws {
        let url = TestSupport.temporaryURL(extension: "png")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeAnimatedPNG(to: url, frameCount: 4, delay: 0.2, loop: 2)

        let info = try XCTUnwrap(AnimationDecoder.info(at: url))
        XCTAssertEqual(info.frameCount, 4)
        XCTAssertEqual(info.loopCount, 2)
        XCTAssertEqual(info.pixelSize, CGSize(width: 32, height: 24))
        XCTAssertEqual(info.durations.count, 4)
        for duration in info.durations {
            XCTAssertEqual(duration, 0.2, accuracy: 0.03)
        }
    }

    func testWebPMetadata() throws {
        let url = TestSupport.temporaryURL(extension: "webp")
        defer { try? FileManager.default.removeItem(at: url) }
        try webpFixtureData().write(to: url)

        let info = try XCTUnwrap(AnimationDecoder.info(at: url))
        XCTAssertEqual(info.frameCount, 3)
        XCTAssertEqual(info.loopCount, 0)
        XCTAssertEqual(info.pixelSize, CGSize(width: 64, height: 64))
        for duration in info.durations {
            XCTAssertEqual(duration, 0.1, accuracy: 0.02)
        }
    }

    func testMultipageTIFFIsNotAnimation() throws {
        let url = TestSupport.temporaryURL(extension: "tiff")
        defer { try? FileManager.default.removeItem(at: url) }
        let image = try XCTUnwrap(TestSupport.makeRGBImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.tiff.identifier as CFString,
            2,
            nil
        ))
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        XCTAssertNil(AnimationDecoder.info(at: url))
    }

    func testStaticImageIsNotAnimation() throws {
        let url = TestSupport.temporaryURL(extension: "png")
        defer { try? FileManager.default.removeItem(at: url) }
        let image = try XCTUnwrap(TestSupport.makeRGBImage())
        try TestSupport.write(image, to: url, type: .png)

        XCTAssertNil(AnimationDecoder.info(at: url))
    }

    // MARK: - 解帧

    func testFrameDecodeRespectsTargetSize() async throws {
        let url = TestSupport.temporaryURL(extension: "gif")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeAnimatedGIF(to: url, frameCount: 3, delay: 0.1, loop: 0)

        let decoder = AnimationFrameDecoder()
        let decoded = await decoder.frame(at: url, index: 1, targetPixelSize: 16)
        let frame = try XCTUnwrap(decoded)
        XCTAssertEqual(max(frame.width, frame.height), 16)
        let missing = await decoder.frame(at: url, index: 99, targetPixelSize: 16)
        XCTAssertNil(missing)
    }

    func testAPNGFrameDecode() async throws {
        let url = TestSupport.temporaryURL(extension: "png")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeAnimatedPNG(to: url, frameCount: 4, delay: 0.2, loop: 2)

        let decoder = AnimationFrameDecoder()
        let decoded = await decoder.frame(at: url, index: 2, targetPixelSize: 16)
        let frame = try XCTUnwrap(decoded)
        XCTAssertEqual(max(frame.width, frame.height), 16)
    }

    func testWebPFrameDecode() async throws {
        let url = TestSupport.temporaryURL(extension: "webp")
        defer { try? FileManager.default.removeItem(at: url) }
        try webpFixtureData().write(to: url)

        let decoder = AnimationFrameDecoder()
        let decoded = await decoder.frame(at: url, index: 1, targetPixelSize: 32)
        let frame = try XCTUnwrap(decoded)
        XCTAssertEqual(max(frame.width, frame.height), 32)
    }

    // MARK: - 预算

    func testBudget1080pUsesTwoSlots() {
        let canvas = CGSize(width: 1920, height: 1080)
        let target = AnimationFrameBudget.targetLongestSide(canvas: canvas, displayLongestSide: 3000)
        XCTAssertEqual(target, 1920)
        let bytes = AnimationFrameBudget.estimatedFrameBytes(canvas: canvas, targetLongestSide: target)
        XCTAssertEqual(AnimationFrameBudget.slotCount(frameBytes: bytes), 2)
    }

    func testBudgetSmallAnimationUsesThreeSlots() {
        let canvas = CGSize(width: 1600, height: 1000)
        let target = AnimationFrameBudget.targetLongestSide(canvas: canvas, displayLongestSide: 3000)
        XCTAssertEqual(target, 1600)
        let bytes = AnimationFrameBudget.estimatedFrameBytes(canvas: canvas, targetLongestSide: target)
        XCTAssertLessThanOrEqual(bytes, AnimationFrameBudget.singleFrameBudgetBytes)
        XCTAssertEqual(AnimationFrameBudget.slotCount(frameBytes: bytes), 3)
    }

    func testBudgetCaps4KToSingleFrameLimit() {
        let canvas = CGSize(width: 3840, height: 2160)
        let target = AnimationFrameBudget.targetLongestSide(canvas: canvas, displayLongestSide: 6000)
        let bytes = AnimationFrameBudget.estimatedFrameBytes(canvas: canvas, targetLongestSide: target)
        XCTAssertLessThanOrEqual(bytes, AnimationFrameBudget.singleFrameBudgetBytes + 64 * 1024)
        XCTAssertEqual(AnimationFrameBudget.slotCount(frameBytes: bytes), 2)
    }

    func testAllFrameModeThreshold() {
        XCTAssertTrue(AnimationFrameBudget.shouldCacheAllFrames(frameCount: 10, frameBytes: 100_000))
        XCTAssertFalse(AnimationFrameBudget.shouldCacheAllFrames(frameCount: 300, frameBytes: 100_000))
        XCTAssertFalse(AnimationFrameBudget.shouldCacheAllFrames(
            frameCount: 240,
            frameBytes: AnimationFrameBudget.allFrameBudgetBytes
        ))
    }

    func testStillFrameBudgetDoesNotUpscaleSmallCanvas() {
        let target = AnimationFrameBudget.stillTargetLongestSide(
            canvas: CGSize(width: 320, height: 200)
        )
        XCTAssertEqual(target, 320)
    }

    func testStillFrameBudgetCapsHugeCanvas() {
        let target = AnimationFrameBudget.stillTargetLongestSide(
            canvas: CGSize(width: 8000, height: 6000)
        )
        XCTAssertLessThan(target, 8000)
        XCTAssertGreaterThan(target, 4000)
    }

    func testBudgetNeverUpscalesBeyondDisplay() {
        let canvas = CGSize(width: 320, height: 240)
        let target = AnimationFrameBudget.targetLongestSide(canvas: canvas, displayLongestSide: 1600)
        XCTAssertEqual(target, 320)
    }

    // MARK: - 夹具

    private func writeAnimatedGIF(to url: URL, frameCount: Int, delay: Double, loop: Int) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.gif.identifier as CFString,
            frameCount,
            nil
        ) else {
            throw fixtureError("无法创建 GIF destination")
        }
        let container: [String: Any] = [
            kCGImagePropertyGIFDictionary as String: [
                kCGImagePropertyGIFLoopCount as String: loop
            ]
        ]
        CGImageDestinationSetProperties(destination, container as CFDictionary)

        for index in 0..<frameCount {
            let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 32, height: 24))
            let properties: [String: Any] = [
                kCGImagePropertyGIFDictionary as String: [
                    kCGImagePropertyGIFDelayTime as String: delay,
                    kCGImagePropertyGIFUnclampedDelayTime as String: delay
                ],
                kCGImageDestinationLossyCompressionQuality as String: 1 - Double(index) * 0.1
            ]
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    private func writeAnimatedPNG(to url: URL, frameCount: Int, delay: Double, loop: Int) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            frameCount,
            nil
        ) else {
            throw fixtureError("无法创建 PNG destination")
        }
        let container: [String: Any] = [
            kCGImagePropertyPNGDictionary as String: [
                kCGImagePropertyAPNGLoopCount as String: loop
            ]
        ]
        CGImageDestinationSetProperties(destination, container as CFDictionary)

        for _ in 0..<frameCount {
            let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 32, height: 24))
            let properties: [String: Any] = [
                kCGImagePropertyPNGDictionary as String: [
                    kCGImagePropertyAPNGDelayTime as String: delay,
                    kCGImagePropertyAPNGUnclampedDelayTime as String: delay
                ]
            ]
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    /// 3 帧 64×64、每帧 100ms 的动画 WebP（ImageIO 不支持写动图 WebP，只能内置夹具）。
    private func webpFixtureData() throws -> Data {
        let base64 = "UklGRsYAAABXRUJQVlA4WAoAAAACAAAAPwAAPwAAQU5JTQYAAAD/////AABBTk1GLgAAAAAAAAAAAD8AAD8AAGQAAANWUDhMFQAAAC8/wA8ABxD9j/4HgITw/70W0f/UDwBBTk1GLgAAAAAAAAAAAB8AAD8AAGQAAABWUDhMFQAAAC8fwA8AB9D/iP4HgITw/7wa0f/UBwBBTk1GLgAAAAAAAAAAAD8AAD8AAGQAAABWUDhMFQAAAC8/wA8ABxDR//4HgITw/70W0f/UDwA="
        guard let data = Data(base64Encoded: base64) else {
            throw fixtureError("WebP base64 解码失败")
        }
        return data
    }

    private func fixtureError(_ message: String) -> NSError {
        NSError(domain: "AnimationDecoderTests", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
