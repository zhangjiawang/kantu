import XCTest
@testable import TuYue

final class ThumbnailDiskCacheTests: XCTestCase {
    func testStoreAndLoad() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tuyue-thumb-cache-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let cache = ThumbnailDiskCache(directory: directory, maxBytes: 10 * 1024 * 1024)
        let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 120, height: 80))
        await cache.store(image, for: "key-a")

        let loaded = await cache.image(for: "key-a")
        XCTAssertEqual(loaded?.width, 120)
        XCTAssertEqual(loaded?.height, 80)
        let count = await cache.cachedFileCount()
        XCTAssertEqual(count, 1)

        await cache.removeAll()
        let afterClear = await cache.image(for: "key-a")
        XCTAssertNil(afterClear)
    }

    func testTrimRemovesWhenOverLimit() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tuyue-thumb-trim-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let cache = ThumbnailDiskCache(directory: directory, maxBytes: 200)
        let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 240, height: 160))
        await cache.store(image, for: "key-a")
        await cache.trim()

        let loaded = await cache.image(for: "key-a")
        XCTAssertNil(loaded)
        let count = await cache.cachedFileCount()
        XCTAssertEqual(count, 0)
    }
}
