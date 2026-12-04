import Foundation
import CoreGraphics

/// 缩放上限设置。0 表示不限制；默认 3200%。
enum ZoomSettings {
    static let maxZoomPercentKey = "TuYue.maxZoomPercent"
    static let defaultMaxZoomPercent = 3200
    static let minimumZoomScale: CGFloat = 0.15

    static var maxZoomScale: CGFloat {
        let percent = UserDefaults.standard.integer(forKey: maxZoomPercentKey)
        guard percent > 0 else { return .greatestFiniteMagnitude }
        return CGFloat(percent) / 100
    }

    static var isUnlimited: Bool {
        UserDefaults.standard.integer(forKey: maxZoomPercentKey) <= 0
    }

    static func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, minimumZoomScale), maxZoomScale)
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [maxZoomPercentKey: defaultMaxZoomPercent])
    }
}
