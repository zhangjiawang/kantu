import Foundation
import CoreGraphics

enum PinchAnchorMode: String, CaseIterable, Identifiable {
    case center
    case pointer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .center: return "窗口中心"
        case .pointer: return "鼠标指针"
        }
    }
}

/// 缩放上限与捏合锚点设置。0 表示不限制；默认 3200%。
enum ZoomSettings {
    static let maxZoomPercentKey = "KanTu.maxZoomPercent"
    static let pinchAnchorKey = "KanTu.pinchAnchor"
    static let defaultMaxZoomPercent = 3200
    static let defaultPinchAnchor: PinchAnchorMode = .center
    static let minimumZoomScale: CGFloat = 0.15

    static var maxZoomScale: CGFloat {
        let percent = UserDefaults.standard.integer(forKey: maxZoomPercentKey)
        guard percent > 0 else { return .greatestFiniteMagnitude }
        return CGFloat(percent) / 100
    }

    static var pinchAnchor: PinchAnchorMode {
        PinchAnchorMode(rawValue: UserDefaults.standard.string(forKey: pinchAnchorKey) ?? "") ?? defaultPinchAnchor
    }

    static var isUnlimited: Bool {
        UserDefaults.standard.integer(forKey: maxZoomPercentKey) <= 0
    }

    static func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, minimumZoomScale), maxZoomScale)
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            maxZoomPercentKey: defaultMaxZoomPercent,
            pinchAnchorKey: defaultPinchAnchor.rawValue
        ])
    }
}
