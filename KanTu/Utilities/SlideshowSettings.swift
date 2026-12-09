import Foundation

/// 幻灯片播放间隔（秒）。默认 3 秒，范围 1–30。
enum SlideshowSettings {
    static let intervalKey = "KanTu.slideshowInterval"
    static let defaultInterval = 3.0
    static let minimumInterval = 1.0
    static let maximumInterval = 30.0

    static var interval: TimeInterval {
        let raw = UserDefaults.standard.double(forKey: intervalKey)
        guard raw >= minimumInterval else { return defaultInterval }
        return min(raw, maximumInterval)
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [intervalKey: defaultInterval])
    }
}
