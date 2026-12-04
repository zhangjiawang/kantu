import XCTest
import CoreGraphics
@testable import TuYue

@MainActor
final class ROICacheTests: XCTestCase {
    func testContainmentAndItemIsolation() throws {
        let cache = ROICache(maxCost: 1_000_000)
        let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 100, height: 100))
        cache.insert(image, rect: CGRect(x: 0, y: 0, width: 0.5, height: 0.5), for: "item-a")

        XCTAssertNotNil(cache.entry(
            for: "item-a",
            containing: CGRect(x: 0.1, y: 0.1, width: 0.1, height: 0.1)
        ))
        XCTAssertNil(cache.entry(
            for: "item-b",
            containing: CGRect(x: 0.1, y: 0.1, width: 0.1, height: 0.1)
        ))
    }

    func testEvictsOldestWhenOverCostLimit() throws {
        let cache = ROICache(maxCost: 100_000, maxCount: 10)
        let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 100, height: 100))

        cache.insert(image, rect: CGRect(x: 0, y: 0, width: 0.2, height: 0.2), for: "item")
        cache.insert(image, rect: CGRect(x: 0.2, y: 0, width: 0.2, height: 0.2), for: "item")
        cache.insert(image, rect: CGRect(x: 0.4, y: 0, width: 0.2, height: 0.2), for: "item")

        XCTAssertEqual(cache.entryCount, 2)
        XCTAssertNil(cache.entry(for: "item", containing: CGRect(x: 0.05, y: 0.05, width: 0.05, height: 0.05)))
        XCTAssertNotNil(cache.entry(for: "item", containing: CGRect(x: 0.25, y: 0.05, width: 0.05, height: 0.05)))
        XCTAssertNotNil(cache.entry(for: "item", containing: CGRect(x: 0.45, y: 0.05, width: 0.05, height: 0.05)))
    }

    func testRemoveAll() throws {
        let cache = ROICache(maxCost: 1_000_000)
        let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 100, height: 100))
        cache.insert(image, rect: CGRect(x: 0, y: 0, width: 0.5, height: 0.5), for: "item")
        cache.removeAll()
        XCTAssertEqual(cache.entryCount, 0)
        XCTAssertNil(cache.entry(for: "item", containing: CGRect(x: 0.1, y: 0.1, width: 0.1, height: 0.1)))
    }
}
