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
        window.title = "看图"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.toolbar = nil
        // 图片区域不再承担平移手势，拖动背景（含系统三指拖移）时移动整个窗口。
        // 裁剪模式下关闭背景拖动，避免拖动裁剪框时把窗口拖走。
        window.isMovableByWindowBackground = allowsBackgroundDrag
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.contentView?.wantsLayer = true
        window.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
        window.minSize = NSSize(width: minimumWidth, height: 500)
        if let contentWidth = window.contentView?.bounds.width, contentWidth < minimumWidth {
            var frame = window.frame
            frame.size.width += minimumWidth - contentWidth
            window.setFrame(frame, display: true)
        }

        // 保留标准红绿灯；关闭按钮走统一的关闭逻辑，确保未保存确认和退出设置生效。
        if let close = window.standardWindowButton(.closeButton) {
            close.isHidden = false
            close.target = NSApp.delegate
            close.action = #selector(AppDelegate.closeWindowFromMenu(_:))
        }
        window.standardWindowButton(.miniaturizeButton)?.isHidden = false
        window.standardWindowButton(.zoomButton)?.isHidden = false
    }
}
