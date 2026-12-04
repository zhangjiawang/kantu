import XCTest
@testable import TuYue

final class ZoomSettingsTests: XCTestCase {
    func testPinchAnchorTitles() {
        XCTAssertEqual(PinchAnchorMode.center.title, "窗口中心")
        XCTAssertEqual(PinchAnchorMode.pointer.title, "鼠标指针")
    }

    func testPinchAnchorReadsUserDefaults() {
        let defaults = UserDefaults.standard
        let old = defaults.string(forKey: ZoomSettings.pinchAnchorKey)
        defer {
            if let old {
                defaults.set(old, forKey: ZoomSettings.pinchAnchorKey)
            } else {
                defaults.removeObject(forKey: ZoomSettings.pinchAnchorKey)
            }
        }

        defaults.set(PinchAnchorMode.pointer.rawValue, forKey: ZoomSettings.pinchAnchorKey)
        XCTAssertEqual(ZoomSettings.pinchAnchor, .pointer)

        defaults.set("unknown", forKey: ZoomSettings.pinchAnchorKey)
        XCTAssertEqual(ZoomSettings.pinchAnchor, .center)
    }
}
