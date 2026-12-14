import CoreGraphics
import Foundation
import XCTest
@testable import AuraCursorCore

final class AniFileTests: XCTestCase {
    func testAnimationSpeedMultiplierScalesDurationAndClampsInvalidInputs() throws {
        let frames = [
            makeCURFrame(color: (255, 0, 0, 255)),
            makeCURFrame(color: (0, 255, 0, 255))
        ]
        let data = makeANI(frames: frames, displayRate: 6, flags: 1, rate: [6, 6], seq: nil)
        let file = try AniParser.parse(data)

        let normal = try file.makeSpriteSheet(speedMultiplier: 1.0)
        let fast = try file.makeSpriteSheet(speedMultiplier: 2.0)
        let slow = try file.makeSpriteSheet(speedMultiplier: 0.5)

        XCTAssertEqual(normal.frameDuration, 0.1, accuracy: 0.0001)
        XCTAssertEqual(fast.frameDuration, 0.05, accuracy: 0.0001)
        XCTAssertEqual(slow.frameDuration, 0.2, accuracy: 0.0001)
        XCTAssertEqual(fast.frameCount, normal.frameCount)
        XCTAssertEqual(file.effectiveTotalDuration(speedMultiplier: 2.0), 0.1, accuracy: 0.0001)

        XCTAssertEqual(AniFile.clampedSpeed(.nan), 1.0)
        XCTAssertEqual(AniFile.clampedSpeed(-3.0), 1.0)
        XCTAssertEqual(AniFile.clampedSpeed(0.05), AniFile.minSpeed)
        XCTAssertEqual(AniFile.clampedSpeed(20.0), AniFile.maxSpeed)
    }

    func testParsesAnimatedCursor() throws {
        let frames = [
            makeCURFrame(color: (0, 0, 255, 255)),
            makeCURFrame(color: (0, 255, 0, 255)),
            makeCURFrame(color: (255, 0, 0, 255)),
            makeCURFrame(color: (0, 255, 255, 255))
        ]
        let data = makeANI(
            frames: frames,
            displayRate: 6,
            flags: 1,
            rate: [6, 6, 6, 6],
            seq: [0, 2, 1, 3]
        )

        let file = try AniParser.parse(data)
        XCTAssertEqual(file.frameCount, 4)
        XCTAssertEqual(file.sequence, [0, 2, 1, 3])
        XCTAssertEqual(file.width, 32)
        XCTAssertEqual(file.height, 32)
        XCTAssertEqual(file.hotspot, CGPoint(x: 16, y: 16))
        XCTAssertFalse(file.needsCalibration)
        XCTAssertFalse(file.hotspotsDiffer)
        XCTAssertFalse(file.hasMixedSizes)
        XCTAssertEqual(file.frames[0].delay, 0.1, accuracy: 0.0001)
        XCTAssertEqual(file.totalDuration, 0.4, accuracy: 0.0001)

        XCTAssertEqual(pixel(file.frames[1].image, x: 16, y: 16).b, 255)
        XCTAssertEqual(pixel(file.frames[2].image, x: 16, y: 16).g, 255)

        let sheet = try file.makeSpriteSheet()
        XCTAssertEqual(sheet.frameCount, 4)
        XCTAssertEqual(sheet.image.width, 32)
        XCTAssertEqual(sheet.image.height, 128)
        XCTAssertEqual(sheet.frameDuration, 0.1, accuracy: 0.0001)

        // Playback frame 0 sits at the top of the CGImage strip, which is
        // also the frame CGS displays first.
        // Playback frame 0 sits at the top of the CGImage strip, which is
        // also the frame CGS displays first.
        let topStrip = try XCTUnwrap(sheet.image.cropping(
            to: CGRect(x: 0, y: 0, width: 32, height: 32)
        ))
        let bottomStrip = try XCTUnwrap(sheet.image.cropping(
            to: CGRect(x: 0, y: 96, width: 32, height: 32)
        ))
        let top = pixel(topStrip, x: 16, y: 16)
        let bottom = pixel(bottomStrip, x: 16, y: 16)
        XCTAssertEqual(top.r, 255)
        XCTAssertEqual(top.g, 0)
        XCTAssertEqual(bottom.r, 255)
        XCTAssertEqual(bottom.g, 255)
        XCTAssertEqual(bottom.b, 0)
    }

    func testUsesDefaultRate() throws {
        let data = makeANI(
            frames: [makeCURFrame(color: (0, 0, 255, 255))],
            displayRate: 10,
            flags: 1
        )
        let file = try AniParser.parse(data)
        XCTAssertTrue(file.usesDefaultRate)
        XCTAssertFalse(file.usesFallbackRate)
        XCTAssertEqual(file.frames[0].delay, 10.0 / 60.0, accuracy: 0.0001)
    }

    func testFallsBackWhenNoRate() throws {
        let data = makeANI(
            frames: [makeCURFrame(color: (0, 0, 255, 255))],
            displayRate: 0,
            flags: 1
        )
        let file = try AniParser.parse(data)
        XCTAssertTrue(file.usesDefaultRate)
        XCTAssertTrue(file.usesFallbackRate)
        XCTAssertEqual(file.frames[0].delay, 0.1, accuracy: 0.0001)
    }

    func testNonUniformRateIsResampled() throws {
        let frames = [
            makeCURFrame(color: (0, 0, 255, 255)),
            makeCURFrame(color: (0, 255, 0, 255)),
            makeCURFrame(color: (255, 0, 0, 255))
        ]
        let data = makeANI(
            frames: frames,
            displayRate: 6,
            flags: 1,
            rate: [3, 6, 9],
            seq: [0, 1, 2]
        )
        let file = try AniParser.parse(data)
        XCTAssertEqual(file.totalDuration, 0.3, accuracy: 0.0001)

        let sheet = try file.makeSpriteSheet()
        XCTAssertEqual(sheet.frameCount, 6)
        XCTAssertEqual(sheet.image.height, 32 * 6)
        XCTAssertEqual(sheet.frameDuration, 0.05, accuracy: 0.0001)
    }

    func testRawDIBFrameFallsBackToCenter() throws {
        let data = makeANI(
            frames: [makeDIB(color: (0, 0, 255, 255))],
            displayRate: 6,
            flags: 0
        )
        let file = try AniParser.parse(data)
        XCTAssertTrue(file.needsCalibration)
        XCTAssertEqual(file.hotspot, CGPoint(x: 16, y: 16))
    }

    func testICOIconFallsBackToCenter() throws {
        let data = makeANI(
            frames: [makeCURFrame(color: (0, 0, 255, 255), type: 1)],
            displayRate: 6,
            flags: 1
        )
        let file = try AniParser.parse(data)
        XCTAssertTrue(file.needsCalibration)
        XCTAssertEqual(file.hotspot, CGPoint(x: 16, y: 16))
    }

    func testRejectsNonANI() {
        assertThrows(.notAni, try AniParser.parse(Data("not an ani".utf8)))
    }

    func testRejectsTruncatedRIFF() {
        var data = Data("RIFF".utf8)
        data.appendLE(UInt32(9999))
        data.append(contentsOf: "ACON".utf8)
        assertThrows(.truncated("RIFF 长度超出文件"), try AniParser.parse(data))
    }

    func testRejectsZeroFrames() {
        let data = makeANI(
            frames: [makeCURFrame(color: (0, 0, 255, 255))],
            numFrames: 0,
            numSteps: 1,
            displayRate: 6,
            flags: 1
        )
        assertThrows(.noFrames, try AniParser.parse(data))
    }

    func testRejectsTooManyFrames() {
        let data = makeANI(
            frames: [makeCURFrame(color: (0, 0, 255, 255))],
            numFrames: AniParser.maxFrames + 1,
            numSteps: 1,
            displayRate: 6,
            flags: 1
        )
        assertThrows(
            .tooManyFrames(AniParser.maxFrames + 1),
            try AniParser.parse(data)
        )
    }

    func testRejectsTooManySteps() {
        let data = makeANI(
            frames: [makeCURFrame(color: (0, 0, 255, 255))],
            numFrames: 1,
            numSteps: AniParser.maxSteps + 1,
            displayRate: 6,
            flags: 1
        )
        assertThrows(
            .tooManySteps(AniParser.maxSteps + 1),
            try AniParser.parse(data)
        )
    }

    func testRejectsSequenceOutOfRange() {
        let data = makeANI(
            frames: [makeCURFrame(color: (0, 0, 255, 255))],
            numFrames: 1,
            numSteps: 1,
            displayRate: 6,
            flags: 1,
            rate: [6],
            seq: [5]
        )
        assertThrowsAnyAniError(try AniParser.parse(data))
    }

    func testRejectsFileOverLimit() {
        let data = Data(repeating: 0, count: AniParser.maxFileSize + 1)
        assertThrows(.fileTooLarge(AniParser.maxFileSize + 1), try AniParser.parse(data))
    }

    func testCGSAnimationClamperPassesThroughWithin24FrameLimit() throws {
        let frames = (0..<12).map { idx in
            makeCURFrame(color: (UInt8(idx * 10), 100, 200, 255))
        }
        let file = try AniParser.parse(makeANI(frames: frames, displayRate: 3, flags: 1))
        let sheet = try file.makeSpriteSheet()
        let clamped = CGSAnimationClamper.clampVerticalStrips(
            images: [sheet.image],
            frameCount: UInt(sheet.frameCount),
            frameDuration: CGFloat(sheet.frameDuration)
        )
        XCTAssertEqual(clamped.frameCount, 12)
        XCTAssertEqual(clamped.images.count, 1)
        XCTAssertEqual(clamped.images[0].height, 12 * 32)
        XCTAssertEqual(Double(clamped.frameDuration), sheet.frameDuration, accuracy: 0.0001)
    }

    func testCGSAnimationClamperDownsamples30FrameStripTo24PreservingTopOrderAndCycleDuration() throws {
        let frames = (0..<30).map { idx in
            makeCURFrame(color: (0, UInt8(idx * 8), UInt8(255 - idx * 8), 255))
        }
        let file = try AniParser.parse(makeANI(frames: frames, displayRate: 1, flags: 1))
        let sheet1x = try file.makeSpriteSheet()
        XCTAssertEqual(sheet1x.frameCount, 30)

        // Construct a 2x companion strip (64 x 1920) to verify multi-scale clamping
        let ctx2x = CGContext(
            data: nil,
            width: 64,
            height: 64 * 30,
            bitsPerComponent: 8,
            bytesPerRow: 64 * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx2x.draw(sheet1x.image, in: CGRect(x: 0, y: 0, width: 64, height: 64 * 30))
        let sheet2x = ctx2x.makeImage()!

        let clamped = CGSAnimationClamper.clampVerticalStrips(
            images: [sheet1x.image, sheet2x],
            frameCount: 30,
            frameDuration: CGFloat(1.0 / 60.0)
        )
        XCTAssertEqual(clamped.frameCount, 24)
        XCTAssertEqual(clamped.images.count, 2)
        XCTAssertEqual(clamped.images[0].width, 32)
        XCTAssertEqual(clamped.images[0].height, 24 * 32)
        XCTAssertEqual(clamped.images[1].width, 64)
        XCTAssertEqual(clamped.images[1].height, 24 * 64)
        // Total cycle period (30 * 1/60 = 0.5s) must remain 24 * duration == 0.5s
        XCTAssertEqual(Double(clamped.frameCount) * Double(clamped.frameDuration), 0.5, accuracy: 0.0001)

        // Frame 0 (top of strip, y = 4) must keep frame 0 color (r=255, g=0, b=0)
        let topPx = pixel(clamped.images[0], x: 4, y: 4)
        XCTAssertEqual(topPx.r, 255)
        XCTAssertEqual(topPx.g, 0)
        // Last frame (dstIndex = 23 -> srcIndex = (23*30)/24 = 28 -> g = 28*8 = 224, r = 255-224 = 31)
        let bottomPx = pixel(clamped.images[0], x: 4, y: 23 * 32 + 4)
        XCTAssertEqual(bottomPx.r, 31)
        XCTAssertEqual(bottomPx.g, 224)
    }

    func testCGSAnimationClamperHandlesGrayscaleColorSpaceAndNonUniformHoldProportions() throws {
        // 1. Grayscale CGImage (non-.rgb colorSpace) must convert cleanly to RGBA without returning unclamped 30 frames
        let grayCtx = CGContext(
            data: nil,
            width: 24,
            height: 24 * 30,
            bitsPerComponent: 8,
            bytesPerRow: 24,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        )!
        let grayStrip = grayCtx.makeImage()!
        let grayClamped = CGSAnimationClamper.clampVerticalStrips(
            images: [grayStrip],
            frameCount: 30,
            frameDuration: CGFloat(1.0 / 60.0)
        )
        XCTAssertEqual(grayClamped.frameCount, 24)
        XCTAssertEqual(grayClamped.images[0].height, 24 * 24)

        // 2. >24-step non-uniform .ani keeps relative hold ratio when makeSpriteSheet uses default 500-tick budget first
        var frames: [Data] = [makeCURFrame(color: (0, 0, 255, 255))] // Step 0: long red pause (30 jiffies)
        var rates: [UInt32] = [30]
        for _ in 1..<26 {
            frames.append(makeCURFrame(color: (255, 0, 0, 255))) // Steps 1..25: short blue steps (1 jiffy each)
            rates.append(1)
        }
        let file = try AniParser.parse(makeANI(frames: frames, displayRate: 1, flags: 1, rate: rates))
        let fullSheet = try file.makeSpriteSheet()
        let clamped = CGSAnimationClamper.clampVerticalStrips(
            images: [fullSheet.image],
            frameCount: UInt(fullSheet.frameCount),
            frameDuration: CGFloat(fullSheet.frameDuration)
        )
        XCTAssertEqual(clamped.frameCount, 24)
        // Step 0 represents 30 / 55 (~54.5%) of the timeline, so at least 10 of the 24 output frames must remain red
        var redFrameCount = 0
        for idx in 0..<24 {
            if pixel(clamped.images[0], x: 4, y: idx * 32 + 4).r > 200 {
                redFrameCount += 1
            }
        }
        XCTAssertGreaterThanOrEqual(redFrameCount, 10)
    }

    private func assertThrows(
        _ expected: AniParseError,
        _ body: @autoclosure () throws -> AniFile,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try body(), file: file, line: line) { error in
            XCTAssertEqual(error as? AniParseError, expected, file: file, line: line)
        }
    }

    private func assertThrowsAnyAniError(
        _ body: @autoclosure () throws -> AniFile,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try body(), file: file, line: line) { error in
            XCTAssertTrue(error is AniParseError, "expected AniParseError, got \(error)", file: file, line: line)
        }
    }
}

private func makeANI(
    frames: [Data],
    numFrames: Int? = nil,
    numSteps: Int? = nil,
    displayRate: UInt32,
    flags: UInt32,
    rate: [UInt32]? = nil,
    seq: [UInt32]? = nil
) -> Data {
    let frameCount = numFrames ?? frames.count
    let stepCount = numSteps ?? frames.count

    var anih = Data()
    anih.appendLE(UInt32(36))
    anih.appendLE(UInt32(frameCount))
    anih.appendLE(UInt32(stepCount))
    anih.appendLE(UInt32(0))
    anih.appendLE(UInt32(0))
    anih.appendLE(UInt32(0))
    anih.appendLE(UInt32(0))
    anih.appendLE(displayRate)
    anih.appendLE(flags)

    var body = Data("ACON".utf8)
    body.append(chunk("anih", anih))
    if let rate {
        var payload = Data()
        for value in rate { payload.appendLE(value) }
        body.append(chunk("rate", payload))
    }
    if let seq {
        var payload = Data()
        for value in seq { payload.appendLE(value) }
        body.append(chunk("seq ", payload))
    }

    var list = Data("fram".utf8)
    for frame in frames {
        list.append(chunk("icon", frame))
    }
    body.append(chunk("LIST", list))

    var data = Data("RIFF".utf8)
    data.appendLE(UInt32(body.count))
    data.append(body)
    return data
}

private func chunk(_ id: String, _ payload: Data) -> Data {
    var data = Data(id.utf8)
    data.appendLE(UInt32(payload.count))
    data.append(payload)
    if payload.count % 2 == 1 {
        data.append(0)
    }
    return data
}

private func makeCURFrame(
    color: (b: UInt8, g: UInt8, r: UInt8, a: UInt8),
    type: UInt16 = 2
) -> Data {
    let dib = makeDIB(color: color)
    var data = Data()
    data.appendLE(UInt16(0))
    data.appendLE(type)
    data.appendLE(UInt16(1))
    data.append(contentsOf: [32, 32, 0, 0])
    data.appendLE(UInt16(16))
    data.appendLE(UInt16(16))
    data.appendLE(UInt32(dib.count))
    data.appendLE(UInt32(22))
    data.append(dib)
    return data
}

private func makeDIB(color: (b: UInt8, g: UInt8, r: UInt8, a: UInt8)) -> Data {
    let width = 32
    let height = 32
    let xorStride = ((width * 32 + 31) / 32) * 4
    let andStride = ((width + 31) / 32) * 4
    let row = Data(repeating: 0, count: xorStride)

    var data = Data()
    data.appendLE(UInt32(40))
    data.appendLE(Int32(width))
    data.appendLE(Int32(height * 2))
    data.appendLE(UInt16(1))
    data.appendLE(UInt16(32))
    data.appendLE(UInt32(0))
    data.appendLE(UInt32(xorStride * height + andStride * height))
    data.appendLE(Int32(0))
    data.appendLE(Int32(0))
    data.appendLE(UInt32(0))
    data.appendLE(UInt32(0))
    for _ in 0..<height {
        var mutable = row
        mutable.withUnsafeMutableBytes { buffer in
            let bytes = buffer.bindMemory(to: UInt8.self)
            for x in 0..<width {
                bytes[x * 4] = color.b
                bytes[x * 4 + 1] = color.g
                bytes[x * 4 + 2] = color.r
                bytes[x * 4 + 3] = color.a
            }
        }
        data.append(mutable)
    }
    data.append(Data(repeating: 0, count: andStride * height))
    return data
}

private func pixel(_ image: CGImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
    let width = image.width
    let height = image.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    bytes.withUnsafeMutableBytes { buffer in
        guard let context = CGContext(
            data: buffer.baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }

    let offset = (y * width + x) * 4
    return (bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3])
}

private extension Data {
    mutating func appendLE(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8(value >> 8))
    }

    mutating func appendLE(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }

    mutating func appendLE(_ value: Int32) {
        appendLE(UInt32(bitPattern: value))
    }
}
