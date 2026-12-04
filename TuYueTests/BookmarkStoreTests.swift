import XCTest
@testable import TuYue

final class BookmarkStoreTests: XCTestCase {
    func testSaveResolveAndClear() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tuyue-bookmark-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: directory)
            BookmarkStore.clear()
        }

        BookmarkStore.clear()
        BookmarkStore.save(directory)
        let resolved = BookmarkStore.resolve()
        XCTAssertEqual(resolved?.standardizedFileURL, directory.standardizedFileURL)

        BookmarkStore.clear()
        XCTAssertNil(BookmarkStore.resolve())
    }
}
