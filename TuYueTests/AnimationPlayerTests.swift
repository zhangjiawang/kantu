import XCTest
import CoreGraphics
@testable import TuYue

final class AnimationTimelineTests: XCTestCase {
    func testAdvanceWaitsForDeadline() {
        var timeline = AnimationTimeline(
            durations: [0.1, 0.2, 0.3],
            loopCount: 0,
            startTime: 0
        )
        XCTAssertEqual(timeline.index, 0)
        XCTAssertNil(timeline.advance(to: 0.05))
        XCTAssertEqual(timeline.advance(to: 0.1), 1)
        XCTAssertNil(timeline.advance(to: 0.25))
        XCTAssertEqual(timeline.advance(to: 0.3), 2)
    }

    func testAdvanceSkipsWhenLate() {
        var timeline = AnimationTimeline(
            durations: [0.1, 0.2, 0.3],
            loopCount: 0,
            startTime: 0
        )
        // 当前帧应在 0.3s 结束时显示；0.35s 才轮询，直接跳到第 2 帧。
        XCTAssertEqual(timeline.advance(to: 0.35), 2)
        XCTAssertEqual(timeline.index, 2)
    }

    func testLoopsThenFinishes() {
        var timeline = AnimationTimeline(
            durations: [0.1, 0.1, 0.1],
            loopCount: 2,
            startTime: 0
        )
        XCTAssertEqual(timeline.advance(to: 0.1), 1)
        XCTAssertEqual(timeline.advance(to: 0.2), 2)
        XCTAssertEqual(timeline.advance(to: 0.3), 0)
        XCTAssertEqual(timeline.completedLoops, 1)
        XCTAssertEqual(timeline.advance(to: 0.4), 1)
        XCTAssertEqual(timeline.advance(to: 0.5), 2)
        XCTAssertNil(timeline.advance(to: 0.6))
        XCTAssertTrue(timeline.isFinished)
        XCTAssertEqual(timeline.completedLoops, 2)
    }

    func testInfiniteLoopNeverFinishes() {
        var timeline = AnimationTimeline(
            durations: [0.1, 0.1],
            loopCount: 0,
            startTime: 0
        )
        XCTAssertEqual(timeline.advance(to: 0.2), 0)
        XCTAssertEqual(timeline.advance(to: 1.0), 0)
        XCTAssertFalse(timeline.isFinished)
        XCTAssertGreaterThan(timeline.completedLoops, 0)
    }

    func testRestartResetsDeadlineWithoutCatchUp() {
        var timeline = AnimationTimeline(
            durations: [0.1, 0.2],
            loopCount: 0,
            startTime: 0
        )
        XCTAssertEqual(timeline.advance(to: 0.1), 1)
        timeline.restart(at: 10)
        XCTAssertEqual(timeline.deadline, 10.2, accuracy: 0.0001)
        XCTAssertNil(timeline.advance(to: 10.1))
    }
}

@MainActor
final class AnimationFrameCacheTests: XCTestCase {
    func testEvictsPastFramesOnAdvance() throws {
        let cache = AnimationFrameCache()
        cache.configure(frameCount: 5, slotCount: 3)
        let image = try XCTUnwrap(TestSupport.makeRGBImage())

        cache.store(image, at: 0)
        cache.store(image, at: 1)
        cache.store(image, at: 2)
        XCTAssertEqual(Set(cache.cachedIndices), [0, 1, 2])

        cache.setCurrent(1)
        XCTAssertEqual(Set(cache.cachedIndices), [1, 2])
        XCTAssertEqual(cache.missingWindowIndices(), [3])
    }

    func testWindowWrapsAroundLastFrame() throws {
        let cache = AnimationFrameCache()
        cache.configure(frameCount: 5, slotCount: 3)
        let image = try XCTUnwrap(TestSupport.makeRGBImage())

        cache.store(image, at: 4)
        cache.setCurrent(4)
        XCTAssertEqual(cache.windowIndices(), [4, 0, 1])
        XCTAssertEqual(Set(cache.cachedIndices), [4])
        XCTAssertEqual(cache.missingWindowIndices(), [0, 1])
    }

    func testFailedFrameIsNotRetriedImmediately() {
        let cache = AnimationFrameCache()
        cache.configure(frameCount: 3, slotCount: 3)
        cache.markFailed(1)
        XCTAssertFalse(cache.missingWindowIndices().contains(1))
        XCTAssertEqual(cache.missingWindowIndices(), [0, 2])
    }

    func testEnforceBudgetDropsFarthestFutureFrame() throws {
        let cache = AnimationFrameCache()
        cache.configure(frameCount: 4, slotCount: 3)

        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: 1400,
            height: 1400,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1400, height: 1400))
        let image = try XCTUnwrap(context.makeImage())

        cache.store(image, at: 0)
        cache.store(image, at: 1)
        cache.store(image, at: 2)

        XCTAssertLessThanOrEqual(cache.totalBytes, AnimationFrameBudget.ringBudgetBytes)
        XCTAssertEqual(Set(cache.cachedIndices), [0, 1])
    }

    func testAllFrameModeRetainsEveryFrame() throws {
        let cache = AnimationFrameCache()
        cache.configure(frameCount: 4, slotCount: 4, mode: .allFrames)
        let image = try XCTUnwrap(TestSupport.makeRGBImage())

        for index in 0..<4 {
            cache.store(image, at: index)
        }
        cache.setCurrent(2)
        XCTAssertEqual(cache.mode, .allFrames)
        XCTAssertEqual(Set(cache.cachedIndices), [0, 1, 2, 3])
        XCTAssertEqual(cache.missingWindowIndices(), [])
    }

    func testAllFrameModeFallsBackWhenActualBudgetExceeded() throws {
        let cache = AnimationFrameCache()
        cache.configure(frameCount: 10, slotCount: 10, mode: .allFrames)

        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: 1400,
            height: 1400,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1400, height: 1400))
        let image = try XCTUnwrap(context.makeImage())

        cache.store(image, at: 0)
        cache.store(image, at: 1)
        cache.store(image, at: 2)
        XCTAssertEqual(cache.mode, .ring)
        XCTAssertLessThanOrEqual(cache.totalBytes, AnimationFrameBudget.ringBudgetBytes)
    }

    func testClearFutureKeepsCurrent() throws {
        let cache = AnimationFrameCache()
        cache.configure(frameCount: 5, slotCount: 3)
        let image = try XCTUnwrap(TestSupport.makeRGBImage())
        cache.store(image, at: 1)
        cache.store(image, at: 2)
        cache.setCurrent(1)

        cache.clearFuture()
        XCTAssertEqual(cache.cachedIndices, [1])
        XCTAssertEqual(cache.totalBytes, image.bytesPerRow * image.height)
    }
}
