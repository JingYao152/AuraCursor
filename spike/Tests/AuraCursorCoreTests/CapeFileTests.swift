import CoreGraphics
import XCTest
@testable import AuraCursorCore

final class CapeFileTests: XCTestCase {
    func testCapeExportAndReimportRoundTripStaticAndAnimated() throws {
        let img1x = makeSolidImage(width: 32, height: 32, r: 255, g: 0, b: 0)
        let img2x = makeSolidImage(width: 64, height: 64, r: 0, g: 255, b: 0)
        let aniSheet = makeSolidImage(width: 32, height: 64, r: 0, g: 0, b: 255) // 2 frames of 32x32

        let capeData = try CapeExporter.export(
            capeName: "AuraTestCape",
            author: "Tester",
            roles: [
                CapeExportRoleInput(
                    role: .arrow,
                    hotspot: CGPoint(x: 4, y: 5),
                    frameCount: 1,
                    frameDuration: 0,
                    pointsWidth: 32,
                    pointsHeight: 32,
                    representations: [img1x, img2x]
                ),
                CapeExportRoleInput(
                    role: .wait,
                    hotspot: CGPoint(x: 16, y: 16),
                    frameCount: 2,
                    frameDuration: 0.1,
                    pointsWidth: 32,
                    pointsHeight: 32,
                    representations: [aniSheet]
                )
            ]
        )

        let outcome = try CapeParser.parse(capeData)
        XCTAssertEqual(outcome.capeName, "AuraTestCape")
        XCTAssertEqual(outcome.author, "Tester")
        XCTAssertEqual(outcome.cursors.count, 2)

        let arrow = try XCTUnwrap(outcome.cursors.first { $0.role == .arrow })
        XCTAssertFalse(arrow.isAnimated)
        let parsedCur = try CurParser.parse(arrow.data)
        XCTAssertEqual(parsedCur.images.count, 2)
        XCTAssertEqual(parsedCur.images[0].hotspot, CGPoint(x: 4, y: 5))

        let wait = try XCTUnwrap(outcome.cursors.first { $0.role == .wait })
        XCTAssertTrue(wait.isAnimated)
        let parsedAni = try AniParser.parse(wait.data)
        XCTAssertEqual(parsedAni.frameCount, 2)
        XCTAssertEqual(parsedAni.hotspot, CGPoint(x: 16, y: 16))
    }

    func testCapeKeyMapperHandlesLegacyAndSVariants() {
        XCTAssertEqual(CapeCursorKeyMapper.role(forCapeKey: "com.apple.coregraphics.ArrowS"), .arrow)
        XCTAssertEqual(CapeCursorKeyMapper.role(forCapeKey: "com.apple.coregraphics.IBeamS"), .ibeam)
        XCTAssertEqual(CapeCursorKeyMapper.role(forCapeKey: "PointingHand"), .hand)
        XCTAssertEqual(CapeCursorKeyMapper.role(forCapeKey: "ResizeNorthSouth"), .sizeNS)
        XCTAssertNil(CapeCursorKeyMapper.role(forCapeKey: "com.apple.cursor.999"))
    }

    func testRejectsEmptyOrInvalidPlist() {
        XCTAssertThrowsError(try CapeParser.parse(Data())) { error in
            XCTAssertEqual(error as? CapeParseError, .empty)
        }
        XCTAssertThrowsError(try CapeParser.parse(Data("not a plist".utf8))) { error in
            XCTAssertEqual(error as? CapeParseError, .invalidPlist)
        }
    }

    func testRejectsNonDivisibleAnimatedSpriteSheetHeight() throws {
        let oddSheet = makeSolidImage(width: 32, height: 65, r: 0, g: 128, b: 255)
        let capeData = try CapeExporter.export(
            capeName: "BadAnimCape",
            roles: [
                CapeExportRoleInput(
                    role: .wait,
                    hotspot: CGPoint(x: 16, y: 16),
                    frameCount: 2,
                    frameDuration: 0.1,
                    pointsWidth: 32,
                    pointsHeight: 32,
                    representations: [oddSheet]
                )
            ]
        )
        XCTAssertThrowsError(try CapeParser.parse(capeData)) { error in
            XCTAssertEqual(error as? CapeParseError, .noValidCursors)
        }
    }

    private func makeSolidImage(width: Int, height: Int, r: UInt8, g: UInt8, b: UInt8) -> CGImage {
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(
            red: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: 1
        )
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }
}
