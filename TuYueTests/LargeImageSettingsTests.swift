import XCTest
@testable import TuYue

final class LargeImageSettingsTests: XCTestCase {
    func testDefaultModeIsFullImage() {
        let defaults = UserDefaults.standard
        let old = defaults.string(forKey: LargeImageSettings.modeKey)
        defer {
            if let old {
                defaults.set(old, forKey: LargeImageSettings.modeKey)
            } else {
                defaults.removeObject(forKey: LargeImageSettings.modeKey)
            }
        }
        defaults.removeObject(forKey: LargeImageSettings.modeKey)
        LargeImageSettings.registerDefaults()
        XCTAssertEqual(LargeImageSettings.mode, .fullImage)
    }

    func testModeRoundTrip() {
        let defaults = UserDefaults.standard
        let old = defaults.string(forKey: LargeImageSettings.modeKey)
        defer {
            if let old {
                defaults.set(old, forKey: LargeImageSettings.modeKey)
            } else {
                defaults.removeObject(forKey: LargeImageSettings.modeKey)
            }
        }
        defaults.set(LargeImageDisplayMode.roi.rawValue, forKey: LargeImageSettings.modeKey)
        XCTAssertEqual(LargeImageSettings.mode, .roi)
    }
}
