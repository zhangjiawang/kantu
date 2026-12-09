import SwiftUI

/// 面板边缘聚光：鼠标靠近哪条边，哪段边框就亮起，面板中间保持干净。
/// 与工具栏按钮的圆形光晕不同，这里只点亮描边，适合文字密集的信息面板。
struct EdgeSpotlight: ViewModifier {
    var cornerRadius: CGFloat = 17

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pointer: CGPoint?
    @State private var glowOpacity: Double = 0

    func body(content: Content) -> some View {
        content
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let location):
                    pointer = location
                    if glowOpacity < 1 {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                            glowOpacity = 1
                        }
                    }
                case .ended:
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.30)) {
                        glowOpacity = 0
                    }
                }
            }
            .overlay {
                if let pointer {
                    spotlightOverlay(pointer: pointer)
                        .opacity(glowOpacity)
                        .allowsHitTesting(false)
                }
            }
            .onDisappear {
                pointer = nil
                glowOpacity = 0
            }
    }

    @ViewBuilder
    private func spotlightOverlay(pointer: CGPoint) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            if size.width > 0, size.height > 0 {
                let center = UnitPoint(
                    x: min(max(pointer.x / size.width, 0), 1),
                    y: min(max(pointer.y / size.height, 0), 1)
                )
                let radius = max(size.width, size.height) * 0.62
                let border = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

                ZStack {
                    // 宽而淡的柔光：模拟描边向外发光。
                    border.strokeBorder(
                        RadialGradient(
                            colors: [
                                Color.white.opacity(0.16),
                                Color.white.opacity(0.04),
                                Color.clear
                            ],
                            center: center,
                            startRadius: 0,
                            endRadius: radius
                        ),
                        lineWidth: 5
                    )

                    // 细亮线：鼠标处的边框最清晰。
                    border.strokeBorder(
                        RadialGradient(
                            colors: [
                                Color.white.opacity(0.9),
                                Color.white.opacity(0.28),
                                Color.white.opacity(0)
                            ],
                            center: center,
                            startRadius: 0,
                            endRadius: radius
                        ),
                        lineWidth: 1.4
                    )
                }
                .blendMode(.plusLighter)
            }
        }
    }
}

extension View {
    func edgeSpotlight(cornerRadius: CGFloat = 17) -> some View {
        modifier(EdgeSpotlight(cornerRadius: cornerRadius))
    }
}
