import CoreGraphics
import Foundation

public enum CursorMirrorTransform {
    /// 对任意单张 CGImage 或垂直拼接的多帧 sprite sheet 执行无损水平镜像翻转，保留 Alpha 与帧序。
    public static func flipHorizontally(_ image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.translateBy(x: CGFloat(width), y: 0)
        ctx.scaleBy(x: -1, y: 1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    /// 基于逻辑宽度（pt/px）精确重算水平镜像后的点击热点坐标，并钳制在 `[0, logicalWidth - 1]` 范围内。
    public static func mirroredHotspot(_ hotspot: CGPoint, logicalWidth: CGFloat) -> CGPoint {
        guard logicalWidth > 1 else {
            return CGPoint(x: 0, y: hotspot.y)
        }
        let maxX = logicalWidth - 1
        let flippedX = (maxX - hotspot.x).rounded()
        let clampedX = min(max(0, flippedX), maxX)
        return CGPoint(x: clampedX, y: hotspot.y)
    }
}
