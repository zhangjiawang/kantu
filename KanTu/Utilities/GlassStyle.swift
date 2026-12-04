import SwiftUI

struct FloatingGlassStyle: ViewModifier {
    var cornerRadius: CGFloat = 22

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            // Liquid Glass 会跟随背后内容变亮；固定的深色 tint 保证白色文字始终可读。
            content
                .background(shape.fill(Color.black.opacity(0.16)))
                .glassEffect(
                    .regular.tint(Color.black.opacity(0.38)),
                    in: shape
                )
                .overlay {
                    shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.32), radius: 22, y: 10)
        } else {
            content
                .background(shape.fill(Color.black.opacity(0.30)))
                .background(.ultraThinMaterial, in: shape)
                .overlay {
                    shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.28), radius: 24, y: 12)
        }
    }
}

extension View {
    func floatingGlass(cornerRadius: CGFloat = 22) -> some View {
        modifier(FloatingGlassStyle(cornerRadius: cornerRadius))
    }
}
