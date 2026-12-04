import AppKit
import SwiftUI

struct WindowConfigurator: NSViewRepresentable {
    var allowsBackgroundDrag = true
    var minimumWidth: CGFloat = 760

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { configure(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { configure(nsView.window) }
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
        window.title = "图阅"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.toolbar = nil
        // 图片区域不再承担平移手势，拖动背景（含系统三指拖移）时移动整个窗口。
        // 裁剪模式下关闭背景拖动，避免拖动裁剪框时把窗口拖走。
        window.isMovableByWindowBackground = allowsBackgroundDrag
        window.backgroundColor = .black
        window.isOpaque = true
        window.hasShadow = true
        window.minSize = NSSize(width: minimumWidth, height: 500)
        if let contentWidth = window.contentView?.bounds.width, contentWidth < minimumWidth {
            var frame = window.frame
            frame.size.width += minimumWidth - contentWidth
            window.setFrame(frame, display: true)
        }

        // The image owns the whole content area. Window commands remain available from the menu.
        [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].forEach {
            window.standardWindowButton($0)?.isHidden = true
        }
    }
}
