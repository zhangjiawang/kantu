import Foundation
import CoreGraphics

enum ViewportMath {
    /// 把平移限制在图片范围内，避免放大后把图片拖出视野。
    static func clampPan(
        _ value: CGPoint,
        baseScale: CGFloat,
        zoom: CGFloat,
        imageSize: CGSize,
        viewportSize: CGSize
    ) -> CGPoint {
        guard
            baseScale > 0,
            zoom > 0,
            imageSize.width > 0,
            imageSize.height > 0,
            viewportSize.width > 0,
            viewportSize.height > 0
        else { return .zero }

        let scale = baseScale * zoom
        let limitX = max(0, (imageSize.width * scale - viewportSize.width) / 2)
        let limitY = max(0, (imageSize.height * scale - viewportSize.height) / 2)
        return CGPoint(
            x: min(max(value.x, -limitX), limitX),
            y: min(max(value.y, -limitY), limitY)
        )
    }
}
