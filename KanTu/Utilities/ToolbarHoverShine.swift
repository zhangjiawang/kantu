import SwiftUI

/// 工具栏按钮 hover：柔和光晕跟随鼠标在按钮内的位置，离开时淡出。
struct ToolbarHoverShine: ViewModifier {
    var cornerRadius: CGFloat = 9
    var enabled: Bool = true
    /// nil 时按视图尺寸自适应（工具栏按钮）；面板可指定固定直径，避免大尺寸下光晕铺满整块区域。
    var glowDiameter: CGFloat? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var pointer: CGPoint?
    @State private var glowOpacity: Double = 0

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .onContinuousHover(coordinateSpace: .local) { phase in
                guard enabled else { return }
                switch phase {
                case .active(let location):
                    pointer = location
                    if !hovering {
                        hovering = true
                    }
                    if glowOpacity < 1 {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                            glowOpacity = 1
                        }
                    }
                case .ended:
                    hovering = false
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.30)) {
                        glowOpacity = 0
                    }
                }
            }
            .overlay {
                if hovering {
                    shape
                        .fill(Color.white.opacity(0.06))
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if let pointer {
                    GeometryReader { proxy in
                        let diameter = glowDiameter ?? max(proxy.size.width, proxy.size.height) * 0.95
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color.white.opacity(0.30),
                                        Color.white.opacity(0.10),
                                        Color.clear
                                    ],
                                    center: .center,
                                    startRadius: 0,
                                    endRadius: diameter * 0.5
                                )
                            )
                            .frame(width: diameter, height: diameter)
                            .position(x: pointer.x, y: pointer.y)
                            .opacity(glowOpacity)
                            .blendMode(.plusLighter)
                            .allowsHitTesting(false)
                    }
                    .clipShape(shape)
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                shape.strokeBorder(
                    Color.white.opacity(hovering ? 0.15 : 0),
                    lineWidth: 1
                )
            }
            .onDisappear {
                hovering = false
                glowOpacity = 0
                pointer = nil
            }
    }
}

extension View {
    func toolbarHoverShine(
        cornerRadius: CGFloat = 9,
        enabled: Bool = true,
        glowDiameter: CGFloat? = nil
    ) -> some View {
        modifier(ToolbarHoverShine(cornerRadius: cornerRadius, enabled: enabled, glowDiameter: glowDiameter))
    }
}
