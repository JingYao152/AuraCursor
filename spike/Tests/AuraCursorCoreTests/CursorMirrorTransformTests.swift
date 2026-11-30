import CoreGraphics
import XCTest
@testable import AuraCursorCore

final class CursorMirrorTransformTests: XCTestCase {
    func testMirroredHotspotCalculationAndClamping() {
        XCTAssertEqual(
            CursorMirrorTransform.mirroredHotspot(CGPoint(x: 4, y: 6), logicalWidth: 32),
            CGPoint(x: 27, y: 6)
        )
        XCTAssertEqual(
            CursorMirrorTransform.mirroredHotspot(CGPoint(x: 0, y: 0), logicalWidth: 32),
            CGPoint(x: 31, y: 0)
        )
        XCTAssertEqual(
            CursorMirrorTransform.mirroredHotspot(CGPoint(x: 31, y: 12), logicalWidth: 32),
            CGPoint(x: 0, y: 12)
        )
        XCTAssertEqual(
            CursorMirrorTransform.mirroredHotspot(CGPoint(x: 100, y: 5), logicalWidth: 32),
            CGPoint(x: 0, y: 5)
        )
    }

    func testFlipHorizontallyMirrorsSingleAndMultiFrameSpriteSheetPreservingOrderAndAlpha() throws {
        // 3 帧垂直 sprite sheet（宽 8，每帧高 4，总高 12）：每帧在左侧 (1, frameTop+1) 画不同颜色像素
        let width = 8
        let frameH = 4
        let totalH = frameH * 3
        let ctx = CGContext(
            data: nil,
            width: width,
            height: totalH,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: totalH))
        // CGContext 原点在左下，依次给三帧在 x=1 处放红/绿/蓝半透明像素
        let colors: [(CGFloat, CGFloat, CGFloat)] = [(1, 0, 0), (0, 1, 0), (0, 0, 1)]
        for (idx, c) in colors.enumerated() {
            ctx.setFillColor(red: c.0, green: c.1, blue: c.2, alpha: 0.5)
            ctx.fill(CGRect(x: 1, y: idx * frameH + 1, width: 1, height: 1))
        }
        let original = try XCTUnwrap(ctx.makeImage())
        let flipped = try XCTUnwrap(CursorMirrorTransform.flipHorizontally(original))

        XCTAssertEqual(flipped.width, width)
        XCTAssertEqual(flipped.height, totalH)

        // 读回像素，验证 x=1 的像素移动到了 x=6（width - 1 - 1），且三帧垂直顺序未颠倒、alpha 保持约 128
        let bytes = readRGBA(flipped)
        for idx in 0..<3 {
            // 图像行 0 在顶部，CGContext 的 y 对应 top-down row = totalH - 1 - y
            let cgY = idx * frameH + 1
            let row = totalH - 1 - cgY
            let origPixelIdx = (row * width + 1) * 4
            let flippedPixelIdx = (row * width + (width - 1 - 1)) * 4

            XCTAssertEqual(bytes[origPixelIdx + 3], 0, "原左侧位置翻转后应为透明")
            XCTAssertGreaterThan(bytes[flippedPixelIdx + 3], 100, "翻转后右侧对称位置应保留 Alpha")
            if idx == 0 { XCTAssertGreaterThan(bytes[flippedPixelIdx], 100) }
            if idx == 1 { XCTAssertGreaterThan(bytes[flippedPixelIdx + 1], 100) }
            if idx == 2 { XCTAssertGreaterThan(bytes[flippedPixelIdx + 2], 100) }
        }
    }

    func testLeftHandedRoleWhitelistExcludesDiagonalResizeAndSymmetricRoles() {
        XCTAssertTrue(CursorRole.arrow.shouldMirrorInLeftHandedMode)
        XCTAssertTrue(CursorRole.hand.shouldMirrorInLeftHandedMode)
        XCTAssertTrue(CursorRole.help.shouldMirrorInLeftHandedMode)
        XCTAssertTrue(CursorRole.appStarting.shouldMirrorInLeftHandedMode)

        XCTAssertFalse(CursorRole.sizeNWSE.shouldMirrorInLeftHandedMode)
        XCTAssertFalse(CursorRole.sizeNESW.shouldMirrorInLeftHandedMode)
        XCTAssertFalse(CursorRole.ibeam.shouldMirrorInLeftHandedMode)
        XCTAssertFalse(CursorRole.cross.shouldMirrorInLeftHandedMode)
        XCTAssertFalse(CursorRole.sizeNS.shouldMirrorInLeftHandedMode)
        XCTAssertFalse(CursorRole.sizeWE.shouldMirrorInLeftHandedMode)
        XCTAssertFalse(CursorRole.wait.shouldMirrorInLeftHandedMode)
    }

    func testLegacyPreferencesJSONDecodesBackwardCompatibly() throws {
        let legacyJSON = """
        {
          "autoApplyOnDrop": true,
          "libraryFilter": "applicable",
          "libraryViewMode": "flat"
        }
        """
        let decoded = try JSONDecoder().decode(AuraPreferences.self, from: Data(legacyJSON.utf8))
        XCTAssertTrue(decoded.autoApplyOnDrop)
        XCTAssertEqual(decoded.libraryFilter, .applicable)
        XCTAssertEqual(decoded.libraryViewMode, .flat)
        XCTAssertFalse(decoded.isLeftHandedMode)
    }

    private func readRGBA(_ image: CGImage) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let ctx = CGContext(
            data: &data,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return data
    }
}
