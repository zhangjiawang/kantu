import XCTest
@testable import TuYue

final class ImageDecodePolicyTests: XCTestCase {
    func testSmallImageKeepsOriginalLongestEdge() {
        XCTAssertEqual(ImageDecodePolicy.maxPixelSize(width: 4000, height: 3000), 4000)
        XCTAssertEqual(ImageDecodePolicy.maxPixelSize(width: 6000, height: 4000), 6000)
    }

    func testPixelLimitScalesDownHugeImage() {
        let result = ImageDecodePolicy.maxPixelSize(
            width: 12000,
            height: 10000,
            budgetPixels: 64_000_000,
            maxDimension: 16_384
        )
        XCTAssertGreaterThanOrEqual(result, 8000)
        XCTAssertLessThanOrEqual(result, 9000)
    }

    func testLongEdgeLimit() {
        XCTAssertEqual(ImageDecodePolicy.maxPixelSize(
            width: 30000,
            height: 1000,
            budgetPixels: 64_000_000,
            maxDimension: 16_384
        ), 16_384)
    }

    func testFullBudgetAllowsLongScreenshot() {
        XCTAssertEqual(ImageDecodePolicy.maxPixelSize(
            width: 2306,
            height: 34131,
            budgetPixels: 120_000_000,
            maxDimension: 65_536
        ), 34131)
    }

    func testInvalidDimensionsFallback() {
        XCTAssertEqual(ImageDecodePolicy.maxPixelSize(width: 0, height: 0), 1)
    }

    func testNeedsROIThresholds() {
        XCTAssertFalse(ImageDecodePolicy.needsROI(width: 6000, height: 4000))
        XCTAssertTrue(ImageDecodePolicy.needsROI(width: 20000, height: 10000))
        XCTAssertTrue(ImageDecodePolicy.needsROI(width: 30000, height: 1000))
    }
}
