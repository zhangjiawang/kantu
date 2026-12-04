import Foundation

enum WindowBehaviorSettings {
    static let escapeClosesWindowKey = "TuYue.escapeClosesWindow"
    static let quitWhenWindowClosesKey = "TuYue.quitWhenWindowCloses"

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
