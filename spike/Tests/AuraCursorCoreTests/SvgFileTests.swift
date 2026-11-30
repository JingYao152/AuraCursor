import CoreGraphics
import Foundation
import XCTest
@testable import AuraCursorCore

final class SvgFileTests: XCTestCase {
    func testParsesVectorCursorRenders1x2x3xAndHonorsDeclaredHotspot() throws {
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" data-hotspot-x="8" data-hotspot-y="4">
          <defs>
            <linearGradient id="grad1" x1="0%" y1="0%" x2="100%" y2="100%">
              <stop offset="0%" stop-color="#38bdf8" />
              <stop offset="100%" stop-color="#6366f1" />
            </linearGradient>
          </defs>
          <g transform="translate(2, 2)">
            <path d="M 4 2 L 4 48 L 16 36 L 26 54 L 32 50 L 22 32 L 40 32 Z" fill="url(#grad1)" stroke="#ffffff" stroke-width="2" stroke-linejoin="round" />
            <circle cx="48" cy="48" r="6" fill="#22c55e" opacity="0.9" />
          </g>
        </svg>
        """
        let data = Data(svg.utf8)
        XCTAssertTrue(SvgParser.looksLikeSVG(data))

        let parsed = try SvgParser.parse(data)
        XCTAssertEqual(parsed.viewBox, CGRect(x: 0, y: 0, width: 64, height: 64))
        XCTAssertEqual(parsed.defaultLogicalSize, 64)

        // Default hotspot at 32pt logical size should scale proportionally from (8, 4) in 64x64 viewBox -> (4, 2)
        XCTAssertEqual(parsed.defaultHotspot(for: 32), CGPoint(x: 4, y: 2))

        let multi = try parsed.renderMultiScale(logicalSize: 32)
        XCTAssertEqual(multi.logicalSize, CGSize(width: 32, height: 32))
        XCTAssertEqual(multi.image1x.width, 32)
        XCTAssertEqual(multi.image1x.height, 32)
        XCTAssertEqual(multi.image2x.width, 64)
        XCTAssertEqual(multi.image2x.height, 64)
        XCTAssertEqual(multi.image3x.width, 96)
        XCTAssertEqual(multi.image3x.height, 96)
        XCTAssertTrue(hasVisiblePixels(multi.image1x), "1x rendered SVG should contain visible pixels")
        XCTAssertTrue(hasVisiblePixels(multi.image2x), "2x rendered SVG should contain visible pixels")
        XCTAssertTrue(hasVisiblePixels(multi.image3x), "3x rendered SVG should contain visible pixels")
    }

    func testNormalizesLargeIconViewBoxAndDefaultsHotspotToOrigin() throws {
        let svg = """
        <svg viewBox="0 0 512 512" width="512" height="512">
          <rect x="64" y="64" width="384" height="384" rx="48" fill="#111827" />
          <path d="M 128 256 A 128 128 0 1 0 384 256 A 128 128 0 1 0 128 256 Z" fill="#f97316" />
        </svg>
        """
        let parsed = try SvgParser.parse(Data(svg.utf8))
        XCTAssertEqual(parsed.defaultLogicalSize, 32)
        XCTAssertEqual(parsed.defaultHotspot(for: 32), .zero)

        let multi48 = try parsed.renderMultiScale(logicalSize: 48)
        XCTAssertEqual(multi48.image1x.width, 48)
        XCTAssertEqual(multi48.image2x.width, 96)
        XCTAssertEqual(multi48.image3x.width, 144)
        XCTAssertTrue(hasVisiblePixels(multi48.image2x))
    }

    func testRejectsUnsafeXXEScriptExternalRefsAndEmptySvg() {
        let xxe = """
        <!DOCTYPE svg [<!ENTITY xxe SYSTEM "file:///etc/passwd">]>
        <svg viewBox="0 0 32 32"><rect width="32" height="32"/></svg>
        """
        XCTAssertThrowsError(try SvgParser.parse(Data(xxe.utf8)))

        let scriptSvg = """
        <svg viewBox="0 0 32 32"><script>alert(1)</script><rect width="32" height="32"/></svg>
        """
        XCTAssertThrowsError(try SvgParser.parse(Data(scriptSvg.utf8)))

        let externalHref = """
        <svg viewBox="0 0 32 32"><image href="https://evil.example/a.png" width="32" height="32"/></svg>
        """
        XCTAssertThrowsError(try SvgParser.parse(Data(externalHref.utf8)))

        let emptySvg = """
        <svg viewBox="0 0 32 32"><g></g></svg>
        """
        XCTAssertThrowsError(try SvgParser.parse(Data(emptySvg.utf8))) { err in
            XCTAssertEqual(err as? SvgError, .emptyGraphics)
        }
    }

    func testIgnoresDrawableShapesInsideDefsAndParsesCompactSvgoArcFlags() throws {
        // Shapes inside <defs> must NOT be treated as drawable canvas shapes
        let defsOnlySvg = """
        <svg viewBox="0 0 32 32">
          <defs><rect width="32" height="32" fill="#ff0000" /></defs>
        </svg>
        """
        XCTAssertThrowsError(try SvgParser.parse(Data(defsOnlySvg.utf8))) { err in
            XCTAssertEqual(err as? SvgError, .emptyGraphics)
        }

        // SVGO-minified compact arc flags (e.g. "0116" = largeArc:0, sweep:1, x:16; "11-16" = largeArc:1, sweep:1, x:-16)
        let svgoSvg = """
        <!-- Copyright header comment -->
        <svg viewBox="0 0 32 32">
          <path d="M8 16a8 8 0 0116 0 8 8 0 11-16 0Z" fill="#0ea5e9" />
        </svg>
        """
        let parsed = try SvgParser.parse(Data(svgoSvg.utf8))
        let multi = try parsed.renderMultiScale(logicalSize: 32)
        XCTAssertTrue(hasVisiblePixels(multi.image1x))
        XCTAssertTrue(hasVisiblePixels(multi.image2x))
    }

    func testMultiSizeCurPairsNative2xRepresentation() throws {
        // Build a 2-image .cur containing 32x32 and 64x64 bitmaps
        let cur32 = makeCurImageData(width: 32, height: 32)
        let cur64 = makeCurImageData(width: 64, height: 64)
        let headerSize = 6 + 2 * 16
        var d = Data()
        appendUInt16(&d, 0)
        appendUInt16(&d, 2)
        appendUInt16(&d, 2)
        // Entry 1: 32x32
        d.append(contentsOf: [32, 32, 0, 0])
        appendUInt16(&d, 4)
        appendUInt16(&d, 4)
        appendUInt32(&d, UInt32(cur32.count))
        appendUInt32(&d, UInt32(headerSize))
        // Entry 2: 64x64
        d.append(contentsOf: [64, 64, 0, 0])
        appendUInt16(&d, 8)
        appendUInt16(&d, 8)
        appendUInt32(&d, UInt32(cur64.count))
        appendUInt32(&d, UInt32(headerSize + cur32.count))
        d.append(cur32)
        d.append(cur64)

        let parsed = try CurParser.parse(d)
        let multi = parsed.multiScaleRepresentations()
        XCTAssertTrue(multi.hasNativeMultiScale)
        XCTAssertEqual(multi.base.width, 32)
        XCTAssertEqual(multi.nativeAdditionalImages.count, 1)
        XCTAssertEqual(multi.nativeAdditionalImages[0].width, 64)
    }

    // MARK: - Helpers

    private func hasVisiblePixels(_ image: CGImage) -> Bool {
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        for i in stride(from: 3, to: bytes.count, by: 4) {
            if bytes[i] > 0 { return true }
        }
        return false
    }

    private func makeCurImageData(width: Int, height: Int) -> Data {
        let pixelBytes = width * height * 4
        let maskBytes = ((width + 31) / 32) * 4 * height
        var d = Data()
        appendUInt32(&d, 40)
        appendInt32(&d, Int32(width))
        appendInt32(&d, Int32(height * 2))
        appendUInt16(&d, 1)
        appendUInt16(&d, 32)
        appendUInt32(&d, 0)
        appendUInt32(&d, UInt32(pixelBytes))
        appendInt32(&d, 0)
        appendInt32(&d, 0)
        appendUInt32(&d, 0)
        appendUInt32(&d, 0)
        d.append(Data(repeating: 0xFF, count: pixelBytes))
        d.append(Data(repeating: 0x00, count: maskBytes))
        return d
    }

    private func appendUInt16(_ d: inout Data, _ v: UInt16) {
        var le = v.littleEndian
        d.append(Data(bytes: &le, count: 2))
    }

    private func appendUInt32(_ d: inout Data, _ v: UInt32) {
        var le = v.littleEndian
        d.append(Data(bytes: &le, count: 4))
    }

    private func appendInt32(_ d: inout Data, _ v: Int32) {
        var le = v.littleEndian
        d.append(Data(bytes: &le, count: 4))
    }
}
