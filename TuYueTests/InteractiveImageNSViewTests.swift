import XCTest
import AppKit
@testable import TuYue

@MainActor
final class InteractiveImageNSViewTests: XCTestCase {
    func testROIChangeRequestsDisplay() throws {
        let view = InteractiveImageNSView(frame: CGRect(x: 0, y: 0, width: 200, height: 120))
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 200, height: 120),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.contentView = view
        let image = try XCTUnwrap(TestSupport.makeRGBImage())

        view.needsDisplay = false
        view.roiImage = image
        XCTAssertTrue(view.needsDisplay)

        view.needsDisplay = false
        view.roiSourceRect = CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        XCTAssertTrue(view.needsDisplay)
    }
}
