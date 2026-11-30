import XCTest
@testable import AuraCursorCore

final class XcursorFileTests: XCTestCase {
    func testParsesStaticMultiSizeXcursorPreservingPerSizeHotspots() throws {
        let xcur = makeSyntheticXcursor(chunks: [
            (nominal: 32, width: 32, height: 32, hotX: 4, hotY: 5, delayMs: 0, r: 255, g: 0, b: 0, a: 255),
            (nominal: 64, width: 64, height: 64, hotX: 9, hotY: 11, delayMs: 0, r: 0, g: 255, b: 0, a: 255)
        ])

        let converted = try XcursorParser.parseAndConvert(xcur, sourceName: "left_ptr", role: .arrow)
        XCTAssertFalse(converted.isAnimated)
        XCTAssertEqual(converted.fileName, "arrow.cur")

        let cur = try CurParser.parse(converted.data)
        XCTAssertEqual(cur.images.count, 2)
        XCTAssertEqual(cur.images[0].width, 32)
        XCTAssertEqual(cur.images[0].hotspot, CGPoint(x: 4, y: 5))
        XCTAssertEqual(cur.images[1].width, 64)
        XCTAssertEqual(cur.images[1].hotspot, CGPoint(x: 9, y: 11))
    }

    func testParsesAnimatedXcursorSelectingLogicalSizeAndPerFrameDelays() throws {
        // 同时含 32px（2帧，不同延迟，其中1帧 delayMs=0）和 96px（2帧），应优先选最接近 32-48px 的 32px 组
        let xcur = makeSyntheticXcursor(chunks: [
            (nominal: 32, width: 32, height: 32, hotX: 16, hotY: 16, delayMs: 50, r: 255, g: 0, b: 0, a: 255),
            (nominal: 32, width: 32, height: 32, hotX: 16, hotY: 16, delayMs: 0, r: 0, g: 0, b: 255, a: 255),
            (nominal: 96, width: 96, height: 96, hotX: 48, hotY: 48, delayMs: 50, r: 255, g: 255, b: 0, a: 255),
            (nominal: 96, width: 96, height: 96, hotX: 48, hotY: 48, delayMs: 100, r: 0, g: 255, b: 255, a: 255)
        ])

        let converted = try XcursorParser.parseAndConvert(xcur, sourceName: "watch", role: .wait)
        XCTAssertTrue(converted.isAnimated)
        XCTAssertEqual(converted.fileName, "wait.ani")

        let ani = try AniParser.parse(converted.data)
        XCTAssertEqual(ani.frameCount, 2)
        XCTAssertEqual(ani.width, 32)
        XCTAssertTrue(ani.rateJiffies.allSatisfy { $0 >= 1 })
    }

    func testRejectsOverlappingTocOffsets() {
        var data = makeSyntheticXcursor(chunks: [
            (nominal: 32, width: 16, height: 16, hotX: 0, hotY: 0, delayMs: 0, r: 255, g: 255, b: 255, a: 255)
        ])
        // 篡改 ntoc=2 并复制同一 TOC 项指向相同偏移
        var ntoc: UInt32 = 2
        data.replaceSubrange(12..<16, with: Data(bytes: &ntoc, count: 4))
        let tocEntry = data.subdata(in: 16..<28)
        // 把 chunk 偏移 +12 并插入重复 TOC
        var shifted = data.subdata(in: 0..<16)
        var pos: UInt32 = 16 + 24
        var toc1 = tocEntry
        toc1.replaceSubrange(8..<12, with: Data(bytes: &pos, count: 4))
        shifted.append(toc1)
        shifted.append(toc1)
        shifted.append(data.subdata(in: 28..<data.count))

        XCTAssertThrowsError(try XcursorParser.parseAndConvert(shifted, sourceName: "dup", role: .arrow))
    }

    func testRejectsDistinctStartOffsetsWithOverlappingByteRanges() {
        // 构造两个不同起始偏移（pos0 = 40, pos1 = 44）但字节区间互相重叠的恶意 Xcursor
        var data = Data("Xcur".utf8)
        appendUInt32LE(&data, 16) // headerSize
        appendUInt32LE(&data, 0x00010000)
        appendUInt32LE(&data, 2) // ntoc = 2 -> tocEnd = 40
        // TOC 0 -> offset 40
        appendUInt32LE(&data, XcursorParser.imageChunkType)
        appendUInt32LE(&data, 16)
        appendUInt32LE(&data, 40)
        // TOC 1 -> offset 76 (落入 chunk 0 的像素区 76..<1100，不同起点但区间重叠)
        appendUInt32LE(&data, XcursorParser.imageChunkType)
        appendUInt32LE(&data, 16)
        appendUInt32LE(&data, 76)

        // Chunk 0 at offset 40: 16x16 (pixels at 76..<1100)
        appendUInt32LE(&data, 36)
        appendUInt32LE(&data, XcursorParser.imageChunkType)
        appendUInt32LE(&data, 16)
        appendUInt32LE(&data, 1)
        appendUInt32LE(&data, 16)
        appendUInt32LE(&data, 16)
        appendUInt32LE(&data, 0)
        appendUInt32LE(&data, 0)
        appendUInt32LE(&data, 0)
        // 在 offset 76 处嵌入合法的 Chunk 1 头 (2x2)，使其在无区间重叠校验时会解析成功
        appendUInt32LE(&data, 36)
        appendUInt32LE(&data, XcursorParser.imageChunkType)
        appendUInt32LE(&data, 16)
        appendUInt32LE(&data, 1)
        appendUInt32LE(&data, 2)
        appendUInt32LE(&data, 2)
        appendUInt32LE(&data, 0)
        appendUInt32LE(&data, 0)
        appendUInt32LE(&data, 0)
        // 补足 16*16*4 字节
        data.append(Data(repeating: 0xFF, count: 16 * 16 * 4))

        XCTAssertThrowsError(try XcursorParser.parseAndConvert(data, sourceName: "overlap", role: .arrow))
    }

    func testThemeImporterIgnoresExternalIndexThemeSymlink() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("xcur-idx-\(UUID().uuidString)", isDirectory: true)
        let themeDir = base.appendingPathComponent("MyThemeDir", isDirectory: true)
        let outsideDir = base.appendingPathComponent("outside", isDirectory: true)
        let cursorsDir = themeDir.appendingPathComponent("cursors", isDirectory: true)
        defer { try? fm.removeItem(at: base) }

        try fm.createDirectory(at: cursorsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: outsideDir, withIntermediateDirectories: true)

        let outsideIndex = outsideDir.appendingPathComponent("secret.theme")
        try Data("[Icon Theme]\nName=LeakedOutsideName\n".utf8).write(to: outsideIndex)
        try fm.createSymbolicLink(atPath: themeDir.appendingPathComponent("index.theme").path, withDestinationPath: outsideIndex.path)

        let arrowBytes = makeSyntheticXcursor(chunks: [
            (nominal: 32, width: 32, height: 32, hotX: 2, hotY: 2, delayMs: 0, r: 255, g: 255, b: 255, a: 255)
        ])
        try arrowBytes.write(to: cursorsDir.appendingPathComponent("left_ptr"))

        let outcome = try XcursorThemeImporter.importTheme(from: themeDir)
        XCTAssertEqual(outcome.themeName, "MyThemeDir")
    }

    func testThemeImporterDeduplicatesAliasesAndBlocksPrefixSimilarEscapeAndCyclicSymlink() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("xcur-test-\(UUID().uuidString)", isDirectory: true)
        let themeDir = base.appendingPathComponent("theme", isDirectory: true)
        let evilDir = base.appendingPathComponent("theme-evil", isDirectory: true)
        let cursorsDir = themeDir.appendingPathComponent("cursors", isDirectory: true)
        defer { try? fm.removeItem(at: base) }

        try fm.createDirectory(at: cursorsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: evilDir, withIntermediateDirectories: true)

        try Data("[Icon Theme]\nName=Bibata Test\n".utf8).write(to: themeDir.appendingPathComponent("index.theme"))

        let arrowBytes = makeSyntheticXcursor(chunks: [
            (nominal: 32, width: 32, height: 32, hotX: 3, hotY: 3, delayMs: 0, r: 200, g: 100, b: 50, a: 255)
        ])
        try arrowBytes.write(to: cursorsDir.appendingPathComponent("left_ptr"))
        // 同目录别名符号链接应去重并保留最高优先级 .arrow
        try fm.createSymbolicLink(atPath: cursorsDir.appendingPathComponent("default").path, withDestinationPath: "left_ptr")

        // 前缀相似目录逃逸攻击：/tmp/.../theme-evil/secret
        let evilFile = evilDir.appendingPathComponent("secret")
        try arrowBytes.write(to: evilFile)
        try fm.createSymbolicLink(atPath: cursorsDir.appendingPathComponent("hand2").path, withDestinationPath: evilFile.path)

        // 循环符号链接
        try fm.createSymbolicLink(atPath: cursorsDir.appendingPathComponent("loop_a").path, withDestinationPath: "loop_b")
        try fm.createSymbolicLink(atPath: cursorsDir.appendingPathComponent("loop_b").path, withDestinationPath: "loop_a")

        let outcome = try XcursorThemeImporter.importTheme(from: themeDir)
        XCTAssertEqual(outcome.themeName, "Bibata Test")
        XCTAssertEqual(outcome.cursors.count, 1)
        XCTAssertEqual(outcome.cursors[0].role, .arrow)
        XCTAssertTrue(outcome.skipped.contains { $0.name == "hand2" && $0.reason.contains("越界") || $0.reason.contains("之外") })
        XCTAssertTrue(outcome.skipped.contains { $0.name == "loop_a" || $0.name == "loop_b" })
    }

    private func makeSyntheticXcursor(
        chunks: [(nominal: Int, width: Int, height: Int, hotX: Int, hotY: Int, delayMs: UInt32, r: UInt8, g: UInt8, b: UInt8, a: UInt8)]
    ) -> Data {
        var data = Data("Xcur".utf8)
        appendUInt32LE(&data, 16) // headerSize
        appendUInt32LE(&data, 0x00010000) // version
        appendUInt32LE(&data, UInt32(chunks.count))

        var chunkBlobs: [Data] = []
        for c in chunks {
            var blob = Data()
            appendUInt32LE(&blob, 36) // chunk header
            appendUInt32LE(&blob, XcursorParser.imageChunkType)
            appendUInt32LE(&blob, UInt32(c.nominal))
            appendUInt32LE(&blob, 1) // version
            appendUInt32LE(&blob, UInt32(c.width))
            appendUInt32LE(&blob, UInt32(c.height))
            appendUInt32LE(&blob, UInt32(c.hotX))
            appendUInt32LE(&blob, UInt32(c.hotY))
            appendUInt32LE(&blob, c.delayMs)
            for _ in 0..<(c.width * c.height) {
                blob.append(c.b)
                blob.append(c.g)
                blob.append(c.r)
                blob.append(c.a)
            }
            chunkBlobs.append(blob)
        }

        var offset = UInt32(16 + chunks.count * 12)
        for (idx, c) in chunks.enumerated() {
            appendUInt32LE(&data, XcursorParser.imageChunkType)
            appendUInt32LE(&data, UInt32(c.nominal))
            appendUInt32LE(&data, offset)
            offset += UInt32(chunkBlobs[idx].count)
        }
        for blob in chunkBlobs {
            data.append(blob)
        }
        return data
    }

    private func appendUInt32LE(_ data: inout Data, _ value: UInt32) {
        var le = value.littleEndian
        data.append(Data(bytes: &le, count: 4))
    }
}
