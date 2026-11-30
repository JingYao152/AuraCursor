import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import AuraCursorCore

final class MediaCursorConverterTests: XCTestCase {
    func testHighResPngGeneratesMultiScaleCurAndZeroHotspot() throws {
        let png = try makePngData(width: 128, height: 128)
        let result = try MediaCursorConverter.convert(png, baseName: "icon")
        XCTAssertFalse(result.isAnimated)
        XCTAssertEqual(result.fileName, "icon.cur")

        let cur = try CurParser.parse(result.data)
        XCTAssertEqual(cur.images.count, 2)
        XCTAssertEqual(cur.images[0].width, 32)
        XCTAssertEqual(cur.images[1].width, 64)
        XCTAssertEqual(cur.images[0].hotspot, CGPoint(x: 0, y: 0))
    }

    func testExtremeAspectRatioPngDoesNotProduceZeroDimension() throws {
        let png = try makePngData(width: 256, height: 4)
        let result = try MediaCursorConverter.convert(png, baseName: "bar")
        let cur = try CurParser.parse(result.data)
        XCTAssertGreaterThanOrEqual(cur.images[0].height, 1)
    }

    func testSingleFrameGifConvertsToStaticCur() throws {
        let gif = try makeGifData(frameCount: 1, width: 32, height: 32, delay: 0.1)
        let result = try MediaCursorConverter.convert(gif, baseName: "still")
        XCTAssertFalse(result.isAnimated)
        XCTAssertEqual(result.fileName, "still.cur")
        let cur = try CurParser.parse(result.data)
        XCTAssertEqual(cur.images.count, 1)
    }

    func testMultiFrameGifConvertsToAniPreservingFrameCountAndDelay() throws {
        let gif = try makeGifData(frameCount: 4, width: 64, height: 64, delay: 0.1)
        let result = try MediaCursorConverter.convert(gif, baseName: "spin")
        XCTAssertTrue(result.isAnimated)
        XCTAssertEqual(result.fileName, "spin.ani")

        let ani = try AniParser.parse(result.data)
        XCTAssertEqual(ani.frameCount, 4)
        XCTAssertEqual(ani.width, 48)
        XCTAssertEqual(ani.totalDuration, 0.4, accuracy: 0.08)
    }

    func testRejectsEmptyInvalidAndOversizedMedia() throws {
        XCTAssertThrowsError(try MediaCursorConverter.convert(Data(), baseName: "empty")) { err in
            XCTAssertEqual(err as? MediaConvertError, .empty)
        }
        XCTAssertThrowsError(try MediaCursorConverter.convert(Data("not-image".utf8), baseName: "bad")) { err in
            XCTAssertEqual(err as? MediaConvertError, .unsupportedMedia)
        }
        let hugePng = try makePngData(width: 1025, height: 32)
        XCTAssertThrowsError(try MediaCursorConverter.convert(hugePng, baseName: "huge")) { err in
            XCTAssertEqual(err as? MediaConvertError, .imageTooLarge(width: 1025, height: 32))
        }
    }

    func testSanitizesPathSeparatorsInBaseName() throws {
        let png = try makePngData(width: 32, height: 32)
        let result = try MediaCursorConverter.convert(png, baseName: " ../evil:name/cursor ")
        XCTAssertFalse(result.fileName.contains("/"))
        XCTAssertFalse(result.fileName.contains(":"))
        XCTAssertTrue(result.fileName.hasSuffix(".cur"))
    }

    private func makePngData(width: Int, height: Int) throws -> Data {
        let img = makeImage(width: width, height: height)
        let mutable = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(mutable, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, img, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return mutable as Data
    }

    private func makeGifData(frameCount: Int, width: Int, height: Int, delay: Double) throws -> Data {
        let mutable = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(mutable, UTType.gif.identifier as CFString, frameCount, nil))
        let fileProps: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
        CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
        let frameProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFUnclampedDelayTime: delay,
                kCGImagePropertyGIFDelayTime: delay
            ]
        ]
        for _ in 0..<frameCount {
            CGImageDestinationAddImage(dest, makeImage(width: width, height: height), frameProps as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return mutable as Data
    }

    private func makeImage(width: Int, height: Int) -> CGImage {
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(red: 0.2, green: 0.6, blue: 0.9, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }
}
