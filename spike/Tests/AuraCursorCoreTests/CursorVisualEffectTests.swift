import CoreGraphics
import Foundation
import XCTest
@testable import AuraCursorCore

final class CursorVisualEffectTests: XCTestCase {
    func testIdentityEffectReturnsOriginalImageUnchanged() throws {
        let img = makeTestImage(width: 16, height: 16)
        let out = try XCTUnwrap(CursorVisualEffect.apply(.none, to: img))
        XCTAssertEqual(out.width, 16)
        XCTAssertEqual(out.height, 16)
        let center = pixel(out, x: 8, y: 8)
        XCTAssertEqual(center.r, 255)
        XCTAssertEqual(center.g, 255)
        XCTAssertEqual(center.b, 255)
        XCTAssertEqual(center.a, 255)
    }

    func testFullTintColorsOpaquePixelsAndPreservesTransparentBackground() throws {
        let img = makeTestImage(width: 16, height: 16)
        let effect = CursorVisualEffect(tintHex: "#FF0000", tintIntensity: 1.0, shadowOpacity: 0.0)
        let out = try XCTUnwrap(CursorVisualEffect.apply(effect, to: img))

        let opaque = pixel(out, x: 8, y: 8)
        XCTAssertGreaterThan(opaque.r, 240)
        XCTAssertLessThan(opaque.g, 15)
        XCTAssertLessThan(opaque.b, 15)
        XCTAssertEqual(opaque.a, 255)

        let transparent = pixel(out, x: 0, y: 0)
        XCTAssertEqual(transparent.a, 0)
    }

    func testMultiFrameSpriteSheetPreservesDimensionsAndIsolatesFrames() throws {
        // 2-frame vertical sprite sheet (16x32): top frame has opaque center, bottom frame is empty
        let ctx = CGContext(
            data: nil,
            width: 16,
            height: 32,
            bitsPerComponent: 8,
            bytesPerRow: 16 * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.clear(CGRect(x: 0, y: 0, width: 16, height: 32))
        // CGContext bottom-left origin: top frame sits at y in 16..<32
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 4, y: 16, width: 8, height: 4))
        let sheet = ctx.makeImage()!

        let effect = CursorVisualEffect(tintHex: "#2F7CF6", tintIntensity: 0.9, shadowOpacity: 0.5)
        let out = try XCTUnwrap(CursorVisualEffect.apply(effect, to: sheet, frameCount: 2))
        XCTAssertEqual(out.width, 16)
        XCTAssertEqual(out.height, 32)

        // Bottom frame (top-left y in 16..<32) must remain completely transparent (no shadow bleed from top frame)
        let bottomFrameTopEdge = pixel(out, x: 8, y: 16)
        XCTAssertEqual(bottomFrameTopEdge.a, 0)
    }

    func testNormalizationClampingAndCodableRoundTrip() throws {
        let bad = CursorVisualEffect(tintHex: "not-a-hex", tintIntensity: 5.0, shadowOpacity: -1.0)
        XCTAssertNil(bad.tintHex)
        XCTAssertEqual(bad.tintIntensity, 1.0)
        XCTAssertEqual(bad.shadowOpacity, 0.0)
        XCTAssertTrue(bad.isIdentity)

        let valid = CursorVisualEffect(tintHex: "2f7cf6", tintIntensity: 0.78, shadowOpacity: 0.42)
        XCTAssertEqual(valid.tintHex, "#2F7CF6")
        let data = try JSONEncoder().encode(valid)
        let decoded = try JSONDecoder().decode(CursorVisualEffect.self, from: data)
        XCTAssertEqual(decoded, valid)
    }

    func testStylePresetsValidationAndBatchRender() throws {
        XCTAssertGreaterThanOrEqual(CursorVisualEffect.stylePresets.count, 5)
        let img = makeTestImage(width: 24, height: 24)
        for preset in CursorVisualEffect.stylePresets {
            if let hex = preset.effect.tintHex {
                XCTAssertEqual(hex, CursorVisualEffect.normalizedHex(hex))
            }
            XCTAssertGreaterThanOrEqual(preset.effect.tintIntensity, 0.0)
            XCTAssertLessThanOrEqual(preset.effect.tintIntensity, 1.0)
            XCTAssertGreaterThanOrEqual(preset.effect.shadowOpacity, 0.0)
            XCTAssertLessThanOrEqual(preset.effect.shadowOpacity, 0.65)
            let rendered = try XCTUnwrap(CursorVisualEffect.apply(preset.effect, to: img))
            XCTAssertEqual(rendered.width, 24)
            XCTAssertEqual(rendered.height, 24)
        }
    }

    private func makeTestImage(width: Int, height: Int) -> CGImage {
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 4, y: 4, width: width - 8, height: height - 8))
        return ctx.makeImage()!
    }

    private func pixel(_ image: CGImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(
                data: buf.baseAddress,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        let offset = (y * image.width + x) * 4
        return (bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3])
    }
}
