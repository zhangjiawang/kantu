import AppKit

enum ColorCopyFormat: String, CaseIterable, Identifiable {
    case hex
    case rgb
    case swiftui

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hex: return "HEX"
        case .rgb: return "RGB"
        case .swiftui: return "SwiftUI Color"
        }
    }
}

enum ColorCopySettings {
    static let key = "KanTu.colorCopyFormat"
    static let defaultValue: ColorCopyFormat = .hex

    static var current: ColorCopyFormat {
        ColorCopyFormat(rawValue: UserDefaults.standard.string(forKey: key) ?? "")
            ?? defaultValue
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [key: defaultValue.rawValue])
    }
}

/// 颜色取样结果，供 UI 显示与复制。
struct SampledColor: Identifiable, Equatable {
    let id = UUID()
    let hex: String
    let rgba: String
    let red: Int
    let green: Int
    let blue: Int
    let alpha: CGFloat
    let nsColor: NSColor

    static func == (lhs: SampledColor, rhs: SampledColor) -> Bool {
        lhs.hex == rhs.hex && lhs.rgba == rhs.rgba
    }

    func copyString(for format: ColorCopyFormat) -> String {
        switch format {
        case .hex:
            return hex
        case .rgb:
            return "rgb(\(red), \(green), \(blue))"
        case .swiftui:
            let r = String(format: "%.3f", Double(red) / 255)
            let g = String(format: "%.3f", Double(green) / 255)
            let b = String(format: "%.3f", Double(blue) / 255)
            if alpha < 0.999 {
                let a = String(format: "%.3f", Double(alpha))
                return "Color(red: \(r), green: \(g), blue: \(b), opacity: \(a))"
            }
            return "Color(red: \(r), green: \(g), blue: \(b))"
        }
    }
}

/// 调用系统吸管取样任意屏幕点的颜色。
enum ColorSampler {
    static func sample(completion: @escaping (SampledColor?) -> Void) {
        let sampler = NSColorSampler()
        sampler.show { color in
            guard let color else {
                completion(nil)
                return
            }
            let srgb = color.usingColorSpace(.deviceRGB) ?? color
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            srgb.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            let r = Int((red * 255).rounded())
            let g = Int((green * 255).rounded())
            let b = Int((blue * 255).rounded())
            let hex = String(format: "#%02X%02X%02X", r, g, b)
            let rgba = "rgba(\(r), \(g), \(b), \(String(format: "%.2f", alpha)))"
            completion(SampledColor(
                hex: hex,
                rgba: rgba,
                red: r,
                green: g,
                blue: b,
                alpha: alpha,
                nsColor: srgb
            ))
        }
    }
}
