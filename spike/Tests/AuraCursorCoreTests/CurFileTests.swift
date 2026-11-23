import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import AuraCursorCore

final class CurFileTests: XCTestCase {
    func testParses32BitCursor() throws {
        let topRow: [UInt8] = [
            255, 0, 0, 255, // blue
            255, 255, 255, 255 // white
        ]
        let bottomRow: [UInt8] = [
            0, 0, 255, 255, // red
            0, 255, 0, 255 // green
        ]
        let dib = makeDIB(
            width: 2,
            height: 2,
            bitCount: 32,
            xorRows: [topRow, bottomRow],
            andRows: [[0, 0, 0, 0], [0, 0, 0, 0]]
        )
        let file = try CurParser.parse(makeCUR([
            TestEntry(width: 2, height: 2, hotspotX: 0, hotspotY: 0, data: dib)
        ]))

        XCTAssertEqual(file.images.count, 1)
        XCTAssertEqual(file.primary.width, 2)
        XCTAssertEqual(file.primary.height, 2)
        XCTAssertEqual(file.primary.bitsPerPixel, 32)
        XCTAssertEqual(
            file.primary.image.bitmapInfo.rawValue,
            CGImageAlphaInfo.last.rawValue
        )
        XCTAssertFalse(file.primary.needsCalibration)
        XCTAssertEqual(pixel(file.primary.image, x: 0, y: 0).b, 255)
        XCTAssertEqual(pixel(file.primary.image, x: 0, y: 0).r, 0)
        XCTAssertEqual(pixel(file.primary.image, x: 1, y: 0).r, 255)
        XCTAssertEqual(pixel(file.primary.image, x: 0, y: 1).r, 255)
        XCTAssertEqual(pixel(file.primary.image, x: 1, y: 1).g, 255)
    }

    func testParses24BitCursor() throws {
        let dib = makeDIB(
            width: 1,
            height: 1,
            bitCount: 24,
            xorRows: [[0x11, 0x22, 0x33, 0]],
            andRows: [[0, 0, 0, 0]]
        )
        let file = try CurParser.parse(makeCUR([
            TestEntry(width: 1, height: 1, hotspotX: 0, hotspotY: 0, data: dib)
        ]))

        XCTAssertEqual(file.primary.bitsPerPixel, 24)
        let color = pixel(file.primary.image, x: 0, y: 0)
        XCTAssertEqual(color.r, 0x33)
        XCTAssertEqual(color.g, 0x22)
        XCTAssertEqual(color.b, 0x11)
        XCTAssertEqual(color.a, 255)
    }

    func testParses8BitPaletteCursor() throws {
        try assertPaletteCursor(bitCount: 8)
    }

    func testParses4BitPaletteCursor() throws {
        try assertPaletteCursor(bitCount: 4)
    }

    func testParses1BitPaletteCursor() throws {
        try assertPaletteCursor(bitCount: 1)
    }

    func testParsesPNGCursor() throws {
        let png = makePNG(width: 2, height: 2)
        let file = try CurParser.parse(makeCUR([
            TestEntry(width: 2, height: 2, hotspotX: 1, hotspotY: 0, data: png)
        ]))

        XCTAssertEqual(file.primary.width, 2)
        XCTAssertEqual(file.primary.height, 2)
        XCTAssertEqual(file.primary.hotspot, CGPoint(x: 1, y: 0))
        XCTAssertFalse(file.primary.needsCalibration)
        XCTAssertEqual(pixel(file.primary.image, x: 0, y: 0).r, 255)
        XCTAssertEqual(pixel(file.primary.image, x: 0, y: 0).a, 255)
    }

    func testChoosesLargestImageAsPrimary() throws {
        let small = makeSolidDIB(width: 2, height: 2)
        let large = makeSolidDIB(width: 4, height: 4)
        let file = try CurParser.parse(makeCUR([
            TestEntry(width: 2, height: 2, hotspotX: 0, hotspotY: 0, data: small),
            TestEntry(width: 4, height: 4, hotspotX: 1, hotspotY: 1, data: large)
        ]))

        XCTAssertEqual(file.images.count, 2)
        XCTAssertEqual(file.primary.width, 4)
        XCTAssertEqual(file.primary.height, 4)
        XCTAssertEqual(file.primary.hotspot, CGPoint(x: 1, y: 1))
    }

    func testOutOfBoundsHotspotFallsBackToCenter() throws {
        let dib = makeSolidDIB(width: 2, height: 2)
        let file = try CurParser.parse(makeCUR([
            TestEntry(width: 2, height: 2, hotspotX: 5, hotspotY: 5, data: dib)
        ]))

        XCTAssertTrue(file.primary.needsCalibration)
        XCTAssertEqual(file.primary.hotspot, CGPoint(x: 1, y: 1))
    }

    func testRejectsICO() {
        let dib = makeSolidDIB(width: 1, height: 1)
        assertThrows(.notCursor, try CurParser.parse(makeCUR([
            TestEntry(width: 1, height: 1, hotspotX: 0, hotspotY: 0, data: dib)
        ], type: 1)))
    }

    func testRejectsTruncatedDirectory() {
        var data = Data()
        data.appendLE(UInt16(0))
        data.appendLE(UInt16(2))
        data.appendLE(UInt16(1))
        assertThrows(.invalidDirectory, try CurParser.parse(data))
    }

    func testRejectsEmptyData() {
        assertThrows(.empty, try CurParser.parse(Data()))
    }

    func testRejectsFileOverLimit() {
        let data = Data(repeating: 0, count: CurParser.maxFileSize + 1)
        assertThrows(.fileTooLarge(CurParser.maxFileSize + 1), try CurParser.parse(data))
    }

    func testRejectsImageOverLimit() {
        let dib = makeOversizedDIB(width: CurParser.maxImageEdge + 1)
        assertThrows(
            .imageTooLarge(width: CurParser.maxImageEdge + 1, height: 1),
            try CurParser.parse(makeCUR([
                TestEntry(width: 0, height: 0, hotspotX: 0, hotspotY: 0, data: dib)
            ]))
        )
    }

    func testRejectsTruncatedPixels() {
        let dib = makeDIB(width: 2, height: 2, bitCount: 32, xorRows: [], andRows: [])
        assertThrowsAnyCurError(try CurParser.parse(makeCUR([
            TestEntry(width: 2, height: 2, hotspotX: 0, hotspotY: 0, data: dib)
        ])))
    }

    private func assertPaletteCursor(bitCount: Int) throws {
        let palette: [(r: UInt8, g: UInt8, b: UInt8)] = [(0, 0, 255), (0, 255, 0)]
        let dib = makePaletteDIB(
            width: 2,
            height: 1,
            bitCount: bitCount,
            palette: palette,
            indices: [0, 1]
        )
        let file = try CurParser.parse(makeCUR([
            TestEntry(width: 2, height: 1, hotspotX: 0, hotspotY: 0, data: dib)
        ]))

        XCTAssertEqual(file.primary.bitsPerPixel, bitCount)
        let first = pixel(file.primary.image, x: 0, y: 0)
        XCTAssertEqual(first.r, 0)
        XCTAssertEqual(first.g, 0)
        XCTAssertEqual(first.b, 255)
        let second = pixel(file.primary.image, x: 1, y: 0)
        XCTAssertEqual(second.r, 0)
        XCTAssertEqual(second.g, 255)
        XCTAssertEqual(second.b, 0)
    }

    private func assertThrows(
        _ expected: CurParseError,
        _ body: @autoclosure () throws -> CurFile,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try body(), file: file, line: line) { error in
            XCTAssertEqual(error as? CurParseError, expected, file: file, line: line)
        }
    }

    private func assertThrowsAnyCurError(
        _ body: @autoclosure () throws -> CurFile,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try body(), file: file, line: line) { error in
            XCTAssertTrue(error is CurParseError, "expected CurParseError, got \(error)", file: file, line: line)
        }
    }
}

private struct TestEntry {
    let width: Int
    let height: Int
    let hotspotX: Int
    let hotspotY: Int
    let data: Data
}

private func makeCUR(_ entries: [TestEntry], type: UInt16 = 2) -> Data {
    var data = Data()
    data.appendLE(UInt16(0))
    data.appendLE(type)
    data.appendLE(UInt16(entries.count))

    var offset = 6 + entries.count * 16
    for entry in entries {
        data.append(UInt8(entry.width == 256 ? 0 : entry.width))
        data.append(UInt8(entry.height == 256 ? 0 : entry.height))
        data.append(0)
        data.append(0)
        data.appendLE(UInt16(entry.hotspotX))
        data.appendLE(UInt16(entry.hotspotY))
        data.appendLE(UInt32(entry.data.count))
        data.appendLE(UInt32(offset))
        offset += entry.data.count
    }
    for entry in entries {
        data.append(entry.data)
    }
    return data
}

private func makeDIB(
    width: Int,
    height: Int,
    bitCount: Int,
    xorRows: [[UInt8]],
    andRows: [[UInt8]]?
) -> Data {
    let xorStride = ((width * bitCount + 31) / 32) * 4
    let andStride = ((width + 31) / 32) * 4
    let hasMask = andRows != nil

    var data = Data()
    data.appendLE(UInt32(40))
    data.appendLE(Int32(width))
    data.appendLE(Int32(hasMask ? height * 2 : height))
    data.appendLE(UInt16(1))
    data.appendLE(UInt16(bitCount))
    data.appendLE(UInt32(0))
    data.appendLE(UInt32(xorStride * height + (hasMask ? andStride * height : 0)))
    data.appendLE(Int32(0))
    data.appendLE(Int32(0))
    data.appendLE(UInt32(0))
    data.appendLE(UInt32(0))
    for row in xorRows.reversed() {
        data.append(contentsOf: row)
    }
    if let andRows {
        for row in andRows.reversed() {
            data.append(contentsOf: row)
        }
    }
    return data
}

private func makeSolidDIB(width: Int, height: Int) -> Data {
    let xorStride = ((width * 32 + 31) / 32) * 4
    let andStride = ((width + 31) / 32) * 4
    let xorRow = [UInt8](repeating: 255, count: xorStride)
    let andRow = [UInt8](repeating: 0, count: andStride)
    return makeDIB(
        width: width,
        height: height,
        bitCount: 32,
        xorRows: Array(repeating: xorRow, count: height),
        andRows: Array(repeating: andRow, count: height)
    )
}

private func makePaletteDIB(
    width: Int,
    height: Int,
    bitCount: Int,
    palette: [(r: UInt8, g: UInt8, b: UInt8)],
    indices: [Int]
) -> Data {
    let xorStride = ((width * bitCount + 31) / 32) * 4
    let andStride = ((width + 31) / 32) * 4
    var row = [UInt8](repeating: 0, count: xorStride)
    for x in 0..<width {
        switch bitCount {
        case 8:
            row[x] = UInt8(indices[x])
        case 4:
            row[x / 2] |= UInt8(indices[x] << (x % 2 == 0 ? 4 : 0))
        case 1:
            row[x / 8] |= UInt8(indices[x] << (7 - (x % 8)))
        default:
            break
        }
    }

    var data = Data()
    data.appendLE(UInt32(40))
    data.appendLE(Int32(width))
    data.appendLE(Int32(height * 2))
    data.appendLE(UInt16(1))
    data.appendLE(UInt16(bitCount))
    data.appendLE(UInt32(0))
    data.appendLE(UInt32(xorStride * height + andStride * height))
    data.appendLE(Int32(0))
    data.appendLE(Int32(0))
    data.appendLE(UInt32(palette.count))
    data.appendLE(UInt32(0))
    for color in palette {
        data.append(color.b)
        data.append(color.g)
        data.append(color.r)
        data.append(0)
    }
    for _ in 0..<height {
        data.append(contentsOf: row)
    }
    for _ in 0..<height {
        data.append(contentsOf: [UInt8](repeating: 0, count: andStride))
    }
    return data
}

private func makeOversizedDIB(width: Int) -> Data {
    let xorStride = ((width * 32 + 31) / 32) * 4
    let andStride = ((width + 31) / 32) * 4
    var data = Data()
    data.appendLE(UInt32(40))
    data.appendLE(Int32(width))
    data.appendLE(Int32(2))
    data.appendLE(UInt16(1))
    data.appendLE(UInt16(32))
    data.appendLE(UInt32(0))
    data.appendLE(UInt32(xorStride + andStride))
    data.appendLE(Int32(0))
    data.appendLE(Int32(0))
    data.appendLE(UInt32(0))
    data.appendLE(UInt32(0))
    data.append(Data(repeating: 0, count: xorStride + andStride))
    return data
}

private func makePNG(width: Int, height: Int) -> Data {
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    for index in 0..<(width * height) {
        bytes[index * 4] = 255
        bytes[index * 4 + 1] = 0
        bytes[index * 4 + 2] = 0
        bytes[index * 4 + 3] = 255
    }
    guard let provider = CGDataProvider(data: Data(bytes) as CFData),
          let image = CGImage(
              width: width,
              height: height,
              bitsPerComponent: 8,
              bitsPerPixel: 32,
              bytesPerRow: width * 4,
              space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGBitmapInfo(
                  rawValue: CGImageAlphaInfo.premultipliedLast.rawValue
                      | CGBitmapInfo.byteOrder32Big.rawValue
              ),
              provider: provider,
              decode: nil,
              shouldInterpolate: false,
              intent: .defaultIntent
          ) else {
        XCTFail("cannot create PNG source image")
        return Data()
    }

    let output = CFDataCreateMutable(nil, 0)!
    guard let destination = CGImageDestinationCreateWithData(
        output,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        XCTFail("cannot create PNG destination")
        return Data()
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        XCTFail("cannot finalize PNG")
        return Data()
    }
    return output as Data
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

    let row = y
    let offset = (row * width + x) * 4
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
