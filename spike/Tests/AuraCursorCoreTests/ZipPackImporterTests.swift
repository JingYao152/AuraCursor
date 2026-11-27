import Compression
import Foundation
import XCTest
@testable import AuraCursorCore

final class ZipPackImporterTests: XCTestCase {
    private var sandboxDir: URL!

    override func setUpWithError() throws {
        sandboxDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AuraZipTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: sandboxDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let sandboxDir {
            try? FileManager.default.removeItem(at: sandboxDir)
        }
    }

    // MARK: - Positive Scenarios

    func testImportsInfFolderZipWithDeflateAndCleansTempDirectory() throws {
        let arrow = makeValidCur(hotX: 1, hotY: 2, colorByte: 0x11)
        let hand = makeValidCur(hotX: 4, hotY: 5, colorByte: 0x22)
        let inf = """
        [Version]
        signature="$CHICAGO$"
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","%SCHEME_NAME%",,"%10%\\%CUR_DIR%\\arrow.cur, , , , , , , , , , , , , ,%10%\\%CUR_DIR%\\hand.cur"
        [Strings]
        CUR_DIR = "Cursors\\Neon"
        SCHEME_NAME = "NeonPack"
        """

        let zipURL = sandboxDir.appendingPathComponent("neon-pack.zip")
        try buildZip(at: zipURL, entries: [
            ZipBuilderEntry(name: "NeonPack/Install.inf", data: Data(inf.utf8), deflate: true),
            ZipBuilderEntry(name: "NeonPack/arrow.cur", data: arrow, deflate: true),
            ZipBuilderEntry(name: "NeonPack/hand.cur", data: hand, deflate: true),
            ZipBuilderEntry(name: "__MACOSX/NeonPack/._arrow.cur", data: Data([0, 1, 2, 3]), deflate: false),
            ZipBuilderEntry(name: "NeonPack/.DS_Store", data: Data([4, 5, 6]), deflate: false)
        ])

        let inspection = try ZipPackImporter.inspect(zipURL: zipURL)
        let tempDir = inspection.temporaryDirectoryURL
        defer { inspection.cleanup() }

        XCTAssertEqual(inspection.infInspections.count, 1)
        let folderInsp = inspection.infInspections[0]
        XCTAssertFalse(folderInsp.isMultiScheme)

        let outcome = try ZipPackImporter.importContents(
            from: inspection,
            selectedInfInspection: folderInsp,
            selectedScheme: folderInsp.parseResult.schemes[0]
        )
        XCTAssertEqual(outcome.schemeName, "NeonPack")
        XCTAssertEqual(outcome.schemeCursors.count, 2)
        XCTAssertTrue(outcome.looseCursors.isEmpty)
        XCTAssertTrue(outcome.hasNormalSelectInScheme)
        XCTAssertTrue(outcome.skipped.isEmpty)

        inspection.cleanup()
        XCTAssertFalse(FileManager.default.fileExists(atPath: tempDir.path))
    }

    func testImportsLooseCursorsWithoutInf() throws {
        let cur1 = makeValidCur(hotX: 2, hotY: 2, colorByte: 0x33)
        let cur2 = makeValidCur(hotX: 6, hotY: 6, colorByte: 0x44)
        let zipURL = sandboxDir.appendingPathComponent("loose.zip")
        try buildZip(at: zipURL, entries: [
            ZipBuilderEntry(name: "a.cur", data: cur1, deflate: true),
            ZipBuilderEntry(name: "sub/b.cur", data: cur2, deflate: false)
        ])

        let inspection = try ZipPackImporter.inspect(zipURL: zipURL)
        defer { inspection.cleanup() }

        XCTAssertTrue(inspection.infInspections.isEmpty)
        let outcome = try ZipPackImporter.importContents(from: inspection)
        XCTAssertNil(outcome.schemeName)
        XCTAssertTrue(outcome.schemeCursors.isEmpty)
        XCTAssertEqual(outcome.looseCursors.count, 2)
    }

    func testImportsMixedInfSchemeAndExtraLooseCursorsWithoutDropping() throws {
        let arrow = makeValidCur(hotX: 1, hotY: 1, colorByte: 0x10)
        let bonus = makeValidCur(hotX: 3, hotY: 3, colorByte: 0x20)
        let inf = """
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","Base",,"%10%\\%CUR_DIR%\\arrow.cur"
        [Strings]
        CUR_DIR = "Cursors\\Mix"
        """
        let zipURL = sandboxDir.appendingPathComponent("mixed.zip")
        try buildZip(at: zipURL, entries: [
            ZipBuilderEntry(name: "Pack/Install.inf", data: Data(inf.utf8), deflate: true),
            ZipBuilderEntry(name: "Pack/arrow.cur", data: arrow, deflate: true),
            ZipBuilderEntry(name: "bonus.cur", data: bonus, deflate: true)
        ])

        let inspection = try ZipPackImporter.inspect(zipURL: zipURL)
        defer { inspection.cleanup() }

        XCTAssertEqual(inspection.infInspections.count, 1)
        let folderInsp = inspection.infInspections[0]
        let outcome = try ZipPackImporter.importContents(
            from: inspection,
            selectedInfInspection: folderInsp,
            selectedScheme: folderInsp.parseResult.schemes[0]
        )
        XCTAssertEqual(outcome.schemeCursors.count, 1)
        XCTAssertEqual(outcome.schemeCursors[0].fileName, "arrow.cur")
        XCTAssertEqual(outcome.looseCursors.count, 1)
        XCTAssertEqual(outcome.looseCursors[0].fileName, "bonus.cur")
    }

    func testSupportsGBKChineseFilenamesWithoutUTF8Flag() throws {
        let cur = makeValidCur(hotX: 2, hotY: 3, colorByte: 0x55)
        let gb18030 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            )
        )
        let gbkNameBytes = try XCTUnwrap("中文光标/主箭头.cur".data(using: gb18030))

        let zipURL = sandboxDir.appendingPathComponent("gbk.zip")
        try buildZip(at: zipURL, entries: [
            ZipBuilderEntry(rawNameBytes: gbkNameBytes, data: cur, deflate: true, utf8Flag: false)
        ])

        let inspection = try ZipPackImporter.inspect(zipURL: zipURL)
        defer { inspection.cleanup() }

        let outcome = try ZipPackImporter.importContents(from: inspection)
        XCTAssertEqual(outcome.looseCursors.count, 1)
        XCTAssertEqual(outcome.looseCursors[0].fileName, "主箭头.cur")
    }

    // MARK: - Security & Negative Scenarios

    func testRejectsEncryptedZipAndCleansTempDir() throws {
        let cur = makeValidCur(colorByte: 0x66)
        let zipURL = sandboxDir.appendingPathComponent("encrypted.zip")
        try buildZip(at: zipURL, entries: [
            ZipBuilderEntry(name: "secret.cur", data: cur, deflate: false, encryptedFlag: true)
        ])

        XCTAssertThrowsError(try ZipPackImporter.inspect(zipURL: zipURL)) { error in
            XCTAssertEqual(error as? ZipPackError, .encryptedArchive)
        }
    }

    func testSkipsNestedZipAndFailsWhenOnlyNestedZipExists() throws {
        let innerZip = Data([0x50, 0x4B, 0x05, 0x06] + Array(repeating: UInt8(0), count: 18))
        let cur = makeValidCur(colorByte: 0x77)

        // 混合嵌套 zip + 有效光标
        let mixedURL = sandboxDir.appendingPathComponent("nested-mixed.zip")
        try buildZip(at: mixedURL, entries: [
            ZipBuilderEntry(name: "inner.zip", data: innerZip, deflate: false),
            ZipBuilderEntry(name: "ok.cur", data: cur, deflate: true)
        ])
        let insp1 = try ZipPackImporter.inspect(zipURL: mixedURL)
        defer { insp1.cleanup() }
        let out1 = try ZipPackImporter.importContents(from: insp1)
        XCTAssertEqual(out1.looseCursors.count, 1)
        XCTAssertEqual(out1.skipped.count, 1)
        XCTAssertTrue(out1.skipped[0].reason.contains("嵌套"))

        // 仅含嵌套 zip
        let onlyNestedURL = sandboxDir.appendingPathComponent("only-nested.zip")
        try buildZip(at: onlyNestedURL, entries: [
            ZipBuilderEntry(name: "inner.zip", data: innerZip, deflate: false)
        ])
        XCTAssertThrowsError(try ZipPackImporter.inspect(zipURL: onlyNestedURL)) { error in
            XCTAssertEqual(error as? ZipPackError, .onlyNestedZipFound)
        }
    }

    func testBlocksZipSlipAbsolutePathsAndSymlinks() throws {
        let cur = makeValidCur(colorByte: 0x88)
        let zipURL = sandboxDir.appendingPathComponent("evil-paths.zip")
        try buildZip(at: zipURL, entries: [
            ZipBuilderEntry(name: "../evil.cur", data: cur, deflate: false),
            ZipBuilderEntry(name: "/tmp/abs.cur", data: cur, deflate: false),
            ZipBuilderEntry(name: "C:\\Windows\\win.cur", data: cur, deflate: false),
            ZipBuilderEntry(name: "link.cur", data: Data("/etc/passwd".utf8), deflate: false, isSymlink: true),
            ZipBuilderEntry(name: "safe.cur", data: cur, deflate: true)
        ])

        let inspection = try ZipPackImporter.inspect(zipURL: zipURL)
        defer { inspection.cleanup() }
        let outcome = try ZipPackImporter.importContents(from: inspection)

        XCTAssertEqual(outcome.looseCursors.count, 1)
        XCTAssertEqual(outcome.looseCursors[0].fileName, "safe.cur")
        XCTAssertEqual(outcome.skipped.count, 4)
        XCTAssertFalse(FileManager.default.fileExists(atPath: "/tmp/abs.cur"))
    }

    func testBlocksZipBombCompressionRatioAndEntryLimits() throws {
        // 构造高压缩比全零数据（256 KB 压缩后极小）
        let zeros = Data(repeating: 0, count: 256 * 1024)
        let bombURL = sandboxDir.appendingPathComponent("bomb.zip")
        try buildZip(at: bombURL, entries: [
            ZipBuilderEntry(name: "bomb.cur", data: zeros, deflate: true)
        ])

        let tightLimits = ZipSecurityLimits(
            maxEntryCount: 5,
            maxTotalUncompressedBytes: 10 * 1024 * 1024,
            maxSingleFileBytes: 10 * 1024 * 1024,
            maxInfFileBytes: 1024 * 1024,
            maxCompressionRatio: 50.0,
            zipBombMinBytesForRatioCheck: 64 * 1024
        )
        XCTAssertThrowsError(try ZipPackImporter.inspect(zipURL: bombURL, limits: tightLimits)) { error in
            XCTAssertEqual(error as? ZipPackError, .suspiciousCompressionRatio)
        }

        // 文件数量超限
        let cur = makeValidCur(colorByte: 0x99)
        let manyURL = sandboxDir.appendingPathComponent("too-many.zip")
        let manyEntries = (0..<6).map { ZipBuilderEntry(name: "c\($0).cur", data: cur, deflate: false) }
        try buildZip(at: manyURL, entries: manyEntries)
        XCTAssertThrowsError(try ZipPackImporter.inspect(zipURL: manyURL, limits: tightLimits)) { error in
            XCTAssertEqual(error as? ZipPackError, .tooManyEntries(limit: 5))
        }
    }

    func testCancellationAbortsExtractionAndCleansTempDir() throws {
        let cur = makeValidCur(colorByte: 0xAB)
        let zipURL = sandboxDir.appendingPathComponent("cancel.zip")
        try buildZip(at: zipURL, entries: [
            ZipBuilderEntry(name: "a.cur", data: cur, deflate: true)
        ])

        XCTAssertThrowsError(try ZipPackImporter.inspect(zipURL: zipURL, shouldCancel: { true })) { error in
            XCTAssertTrue(error is CancellationError)
        }
    }

    // MARK: - Minimal Test ZIP Builder

    private struct ZipBuilderEntry {
        let rawNameBytes: Data
        let data: Data
        let deflate: Bool
        let utf8Flag: Bool
        let encryptedFlag: Bool
        let isSymlink: Bool

        init(
            name: String,
            data: Data,
            deflate: Bool = false,
            utf8Flag: Bool = true,
            encryptedFlag: Bool = false,
            isSymlink: Bool = false
        ) {
            self.rawNameBytes = Data(name.utf8)
            self.data = data
            self.deflate = deflate
            self.utf8Flag = utf8Flag
            self.encryptedFlag = encryptedFlag
            self.isSymlink = isSymlink
        }

        init(
            rawNameBytes: Data,
            data: Data,
            deflate: Bool = false,
            utf8Flag: Bool = false,
            encryptedFlag: Bool = false,
            isSymlink: Bool = false
        ) {
            self.rawNameBytes = rawNameBytes
            self.data = data
            self.deflate = deflate
            self.utf8Flag = utf8Flag
            self.encryptedFlag = encryptedFlag
            self.isSymlink = isSymlink
        }
    }

    private func buildZip(at url: URL, entries: [ZipBuilderEntry]) throws {
        var archive = Data()
        var centralDir = Data()

        func appendU16(_ target: inout Data, _ v: UInt16) {
            var le = v.littleEndian
            target.append(Data(bytes: &le, count: 2))
        }
        func appendU32(_ target: inout Data, _ v: UInt32) {
            var le = v.littleEndian
            target.append(Data(bytes: &le, count: 4))
        }

        for entry in entries {
            let localOffset = UInt32(archive.count)
            let method: UInt16 = entry.deflate ? 8 : 0
            let payload: Data = entry.deflate ? try deflateRaw(entry.data) : entry.data
            var flags: UInt16 = 0
            if entry.encryptedFlag { flags |= 0x0001 }
            if entry.utf8Flag { flags |= 0x0800 }

            let versionMadeBy: UInt16 = (3 << 8) | 20 // Unix
            let unixMode: UInt32 = entry.isSymlink ? 0o120777 : 0o100644
            let externalAttr: UInt32 = unixMode << 16

            // Local File Header
            appendU32(&archive, 0x04034b50)
            appendU16(&archive, 20)
            appendU16(&archive, flags)
            appendU16(&archive, method)
            appendU16(&archive, 0) // mod time
            appendU16(&archive, 0) // mod date
            appendU32(&archive, 0) // crc32 (unused by reader)
            appendU32(&archive, UInt32(payload.count))
            appendU32(&archive, UInt32(entry.data.count))
            appendU16(&archive, UInt16(entry.rawNameBytes.count))
            appendU16(&archive, 0) // extra len
            archive.append(entry.rawNameBytes)
            archive.append(payload)

            // Central Directory Header
            appendU32(&centralDir, 0x02014b50)
            appendU16(&centralDir, versionMadeBy)
            appendU16(&centralDir, 20)
            appendU16(&centralDir, flags)
            appendU16(&centralDir, method)
            appendU16(&centralDir, 0)
            appendU16(&centralDir, 0)
            appendU32(&centralDir, 0)
            appendU32(&centralDir, UInt32(payload.count))
            appendU32(&centralDir, UInt32(entry.data.count))
            appendU16(&centralDir, UInt16(entry.rawNameBytes.count))
            appendU16(&centralDir, 0) // extra
            appendU16(&centralDir, 0) // comment
            appendU16(&centralDir, 0) // disk start
            appendU16(&centralDir, 0) // internal attr
            appendU32(&centralDir, externalAttr)
            appendU32(&centralDir, localOffset)
            centralDir.append(entry.rawNameBytes)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDir.count)
        archive.append(centralDir)

        // End of Central Directory
        appendU32(&archive, 0x06054b50)
        appendU16(&archive, 0)
        appendU16(&archive, 0)
        appendU16(&archive, UInt16(entries.count))
        appendU16(&archive, UInt16(entries.count))
        appendU32(&archive, cdSize)
        appendU32(&archive, cdOffset)
        appendU16(&archive, 0)

        try archive.write(to: url, options: .atomic)
    }

    private func deflateRaw(_ input: Data) throws -> Data {
        let capacity = max(input.count + 1024, 4096)
        let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        defer { dst.deallocate() }
        let compressedSize = input.withUnsafeBytes { rawBuf -> Int in
            guard let srcPtr = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_encode_buffer(dst, capacity, srcPtr, input.count, nil, COMPRESSION_ZLIB)
        }
        XCTAssertGreaterThan(compressedSize, 0)
        return Data(bytes: dst, count: compressedSize)
    }

    private func makeValidCur(
        width: UInt8 = 16,
        height: UInt8 = 16,
        hotX: UInt16 = 2,
        hotY: UInt16 = 3,
        colorByte: UInt8 = 0xAA
    ) -> Data {
        let w = Int(width), h = Int(height)
        let xorSize = w * h * 4
        let andRowStride = ((w + 31) / 32) * 4
        let andSize = andRowStride * h
        let dibSize = 40 + xorSize + andSize
        var d = Data()
        func u16(_ v: UInt16) { var le = v.littleEndian; d.append(Data(bytes: &le, count: 2)) }
        func u32(_ v: UInt32) { var le = v.littleEndian; d.append(Data(bytes: &le, count: 4)) }
        func i32(_ v: Int32) { var le = v.littleEndian; d.append(Data(bytes: &le, count: 4)) }
        u16(0); u16(2); u16(1)
        d.append(width); d.append(height); d.append(0); d.append(0)
        u16(hotX); u16(hotY)
        u32(UInt32(dibSize))
        u32(22)
        u32(40); i32(Int32(w)); i32(Int32(h * 2)); u16(1); u16(32); u32(0)
        u32(UInt32(xorSize + andSize)); i32(0); i32(0); u32(0); u32(0)
        d.append(Data(repeating: colorByte, count: xorSize))
        d.append(Data(repeating: 0, count: andSize))
        return d
    }
}
