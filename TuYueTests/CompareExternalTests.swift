import XCTest
@testable import TuYue

@MainActor
final class CompareExternalTests: XCTestCase {
    func testSetAndClearExternalCompareItem() throws {
        let leftURL = TestSupport.temporaryURL(extension: "png")
        let rightURL = TestSupport.temporaryURL(extension: "png")
        defer {
            try? FileManager.default.removeItem(at: leftURL)
            try? FileManager.default.removeItem(at: rightURL)
            AppModel.shared.clearCompareExternal(side: .left)
            AppModel.shared.clearCompareExternal(side: .right)
            AppModel.shared.mode = .browse
        }
        try TestSupport.write(try XCTUnwrap(TestSupport.makeRGBImage()), to: leftURL, type: .png)
        try TestSupport.write(try XCTUnwrap(TestSupport.makeRGBImage(width: 80, height: 60)), to: rightURL, type: .png)

        let model = AppModel.shared
        model.mode = .compare
        model.setCompareExternal(leftURL, side: .left)
        model.setCompareExternal(rightURL, side: .right)

        XCTAssertEqual(model.compareLeftItem?.url.standardizedFileURL, leftURL.standardizedFileURL)
        XCTAssertEqual(model.compareRightItem?.url.standardizedFileURL, rightURL.standardizedFileURL)
        XCTAssertEqual(model.targetItem?.url.standardizedFileURL, rightURL.standardizedFileURL)

        model.swapCompareSides()
        XCTAssertEqual(model.compareLeftItem?.url.standardizedFileURL, rightURL.standardizedFileURL)
        XCTAssertEqual(model.compareRightItem?.url.standardizedFileURL, leftURL.standardizedFileURL)

        model.clearCompareExternal(side: .left)
        XCTAssertNil(model.compareLeftExternal)
        model.clearCompareExternal(side: .right)
        XCTAssertNil(model.compareRightExternal)
    }
}
