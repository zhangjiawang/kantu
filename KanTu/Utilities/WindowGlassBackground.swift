import AppKit
import SwiftUI

/// 让窗口背后的桌面参与毛玻璃采样；窗口本身需要非不透明。
struct WindowGlassBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        view.autoresizingMask = [.width, .height]
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = .behindWindow
        nsView.state = .active
    }
}

struct LiquidGlassTint: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.black.opacity(0.18),
                    Color.black.opacity(0.28),
                    Color.black.opacity(0.38)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [
                    Color(red: 0.24, green: 0.62, blue: 0.56).opacity(0.18),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 20,
                endRadius: 780
            )
            .blendMode(.screen)

            RadialGradient(
                colors: [
                    Color(red: 0.30, green: 0.34, blue: 0.72).opacity(0.14),
                    Color.clear
                ],
                center: .bottomTrailing,
                startRadius: 40,
                endRadius: 900
            )
            .blendMode(.screen)
        }
        .allowsHitTesting(false)
    }
}
