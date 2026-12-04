import Foundation

enum LargeImageDisplayMode: String, CaseIterable, Identifiable {
    case fullImage
    case roi

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fullImage: return "整图优先"
        case .roi: return "局部高清"
        }
    }
}

enum LargeImageSettings {
    static let modeKey = "TuYue.largeImageDisplayMode"
    static let defaultMode: LargeImageDisplayMode = .fullImage

    static var mode: LargeImageDisplayMode {
        LargeImageDisplayMode(rawValue: UserDefaults.standard.string(forKey: modeKey) ?? "")
            ?? defaultMode
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [modeKey: defaultMode.rawValue])
    }
}
