import AppKit

/// 颜色取样结果，供 UI 显示与复制。
struct SampledColor: Identifiable, Equatable {
    let id = UUID()
    let hex: String
    let rgba: String
    let nsColor: NSColor

    static func == (lhs: SampledColor, rhs: SampledColor) -> Bool {
        lhs.hex == rhs.hex && lhs.rgba == rhs.rgba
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
            completion(SampledColor(hex: hex, rgba: rgba, nsColor: srgb))
        }
    }
}
