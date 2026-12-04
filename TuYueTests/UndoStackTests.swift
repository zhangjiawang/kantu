import XCTest
@testable import TuYue

final class UndoStackTests: XCTestCase {
    func testLIFOOrder() {
        var stack = UndoStack<Int>()
        XCTAssertTrue(stack.isEmpty)
        stack.push(1)
        stack.push(2)
        XCTAssertEqual(stack.count, 2)
        XCTAssertEqual(stack.pop(), 2)
        XCTAssertEqual(stack.pop(), 1)
        XCTAssertNil(stack.pop())
        XCTAssertTrue(stack.isEmpty)
    }
}
