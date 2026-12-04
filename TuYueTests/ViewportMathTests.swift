import XCTest
import CoreGraphics
@testable import TuYue

final class ViewportMathTests: XCTestCase {
    func testFitScaleClampsPanToZero() {
        let result = ViewportMath.clampPan(
            CGPoint(x: 120, y: -80),
            baseScale: 2,
            zoom: 1,
            imageSize: CGSize(width: 100, height: 50),
            viewportSize: CGSize(width: 200, height: 100)
        )
        XCTAssertEqual(result, .zero)
    }

    func testZoomedPanIsClampedToImageBounds() {
        let result = ViewportMath.clampPan(
            CGPoint(x: 1000, y: -1000),
            baseScale: 2,
            zoom: 4,
            imageSize: CGSize(width: 100, height: 50),
            viewportSize: CGSize(width: 200, height: 100)
        )
        XCTAssertEqual(result.x, 300, accuracy: 0.001)
        XCTAssertEqual(result.y, -150, accuracy: 0.001)
    }

    func testPanInsideBoundsIsUnchanged() {
        let value = CGPoint(x: 120, y: -60)
        let result = ViewportMath.clampPan(
            value,
            baseScale: 2,
            zoom: 4,
            imageSize: CGSize(width: 100, height: 50),
            viewportSize: CGSize(width: 200, height: 100)
        )
        XCTAssertEqual(result, value)
    }

    func testInvalidViewportReturnsZero() {
        let result = ViewportMath.clampPan(
            CGPoint(x: 10, y: 10),
            baseScale: 2,
            zoom: 4,
            imageSize: CGSize(width: 100, height: 50),
            viewportSize: .zero
        )
        XCTAssertEqual(result, .zero)
    }
}
