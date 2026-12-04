import Foundation

enum WindowBehaviorSettings {
    static let escapeClosesWindowKey = "KanTu.escapeClosesWindow"
    static let quitWhenWindowClosesKey = "KanTu.quitWhenWindowCloses"

    static let defaultEscapeClosesWindow = true
    static let defaultQuitWhenWindowCloses = true

    static var escapeClosesWindow: Bool {
        UserDefaults.standard.bool(forKey: escapeClosesWindowKey)
    }

    static var quitWhenWindowCloses: Bool {
        UserDefaults.standard.bool(forKey: quitWhenWindowClosesKey)
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            escapeClosesWindowKey: defaultEscapeClosesWindow,
            quitWhenWindowClosesKey: defaultQuitWhenWindowCloses
        ])
    }
}
