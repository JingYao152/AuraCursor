import CoreFoundation
import Foundation
import XCTest
@testable import AuraCursorCore

final class InfFolderPackTests: XCTestCase {
    private var tempDirs: [URL] = []

    override func tearDownWithError() throws {
        for dir in tempDirs {
            try? FileManager.default.removeItem(at: dir)
        }
        tempDirs.removeAll()
    }

    // MARK: - Helpers

    private func makeTempDir() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-inf-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        tempDirs.append(url)
        return url
    }

    private func makeMinimalValidCUR(width: UInt8 = 16, height: UInt8 = 16, hotspotX: UInt16 = 2, hotspotY: UInt16 = 3) -> Data {
        let w = Int(width)
        let h = Int(height)
        let pixelBytes = w * h * 4
        let maskRowBytes = ((w + 31) / 32) * 4
        let maskBytes = maskRowBytes * h
        let dibSize = 40 + pixelBytes + maskBytes

        var data = Data()
        appendLE(UInt16(0), to: &data) // reserved
        appendLE(UInt16(2), to: &data) // type = CUR
        appendLE(UInt16(1), to: &data) // count

        data.append(width)
        data.append(height)
        data.append(0) // color count
        data.append(0) // reserved
        appendLE(hotspotX, to: &data)
        appendLE(hotspotY, to: &data)
        appendLE(UInt32(dibSize), to: &data)
        appendLE(UInt32(22), to: &data) // offset = 6 + 16

        // BITMAPINFOHEADER
        appendLE(UInt32(40), to: &data)
        appendLE(Int32(w), to: &data)
        appendLE(Int32(h * 2), to: &data)
        appendLE(UInt16(1), to: &data)
        appendLE(UInt16(32), to: &data)
        appendLE(UInt32(0), to: &data)
        appendLE(UInt32(pixelBytes + maskBytes), to: &data)
        appendLE(Int32(0), to: &data)
        appendLE(Int32(0), to: &data)
        appendLE(UInt32(0), to: &data)
        appendLE(UInt32(0), to: &data)

        // BGRA pixels
        for _ in 0..<(w * h) {
            data.append(contentsOf: [0xFF, 0x80, 0x20, 0xFF])
        }
        // AND mask
        data.append(Data(repeating: 0, count: maskBytes))
        return data
    }

    private func appendLE<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    // MARK: - InfParser Tests

    func testParsesSingleSchemeUTF8AndIgnoresCommandSections() throws {
        let inf = """
        [Version]
        signature="$CHICAGO$"

        [DefaultInstall]
        AddReg = Scheme.Reg

        [RunOnce]
        cmd /c calc.exe

        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","%SCHEME_NAME%",,"%10%\\%CUR_DIR%\\%pointer%,%10%\\%CUR_DIR%\\%help%,,,,%10%\\%CUR_DIR%\\%text%,,,,,,,,,%10%\\%CUR_DIR%\\%link%"

        [Strings]
        CUR_DIR = "Cursors\\Aura"
        SCHEME_NAME = "Aura Glass"
        pointer = "arrow.cur"
        help = "help.cur"
        text = "ibeam.cur"
        link = "hand.cur"
        """

        let result = try InfParser.parse(Data(inf.utf8))
        XCTAssertEqual(result.schemes.count, 1)
        XCTAssertEqual(result.schemes[0].name, "Aura Glass")
        XCTAssertEqual(result.schemes[0].references.map(\.role), [.arrow, .help, .ibeam, .hand])
        XCTAssertEqual(result.schemes[0].references.map(\.relativePath), ["arrow.cur", "help.cur", "ibeam.cur", "hand.cur"])
        XCTAssertTrue(result.warnings.contains { $0.contains("RunOnce") })
    }

    func testParsesUTF16LEWithAndWithoutBOM() throws {
        let inf = """
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","%SCHEME_NAME%",,"%10%\\%CUR_DIR%\\%pointer%"
        [Strings]
        CUR_DIR = "Cursors\\UTF16"
        SCHEME_NAME = "霓虹指针"
        pointer = "normal.cur"
        """
        let utf16NoBOM = inf.data(using: .utf16LittleEndian)!
        let parsedNoBOM = try InfParser.parse(utf16NoBOM)
        XCTAssertEqual(parsedNoBOM.schemes.first?.name, "霓虹指针")

        var utf16WithBOM = Data([0xFF, 0xFE])
        utf16WithBOM.append(utf16NoBOM)
        let parsedWithBOM = try InfParser.parse(utf16WithBOM)
        XCTAssertEqual(parsedWithBOM.schemes.first?.name, "霓虹指针")
        XCTAssertEqual(parsedWithBOM.encodingName, "UTF-16LE (BOM)")
    }

    func testParsesGB18030ANSI() throws {
        let inf = """
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","%SCHEME_NAME%",,"%10%\\%CUR_DIR%\\%pointer%"
        [Strings]
        CUR_DIR = "Cursors\\CN"
        SCHEME_NAME = "中文主题"
        pointer = "arrow.cur"
        """
        let gb18030Raw = CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
        let data = inf.data(using: String.Encoding(rawValue: gb18030Raw))!
        let parsed = try InfParser.parse(data)
        XCTAssertEqual(parsed.schemes.first?.name, "中文主题")
    }

    func testParsesMultipleSchemes() throws {
        let inf = """
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","Light",,"%10%\\%CUR_DIR%\\light.cur"
        HKCU,"Control Panel\\Cursors\\Schemes","Dark",,"%10%\\%CUR_DIR%\\dark.cur"
        [Strings]
        CUR_DIR = "Cursors\\Dual"
        """
        let parsed = try InfParser.parse(Data(inf.utf8))
        XCTAssertEqual(parsed.schemes.count, 2)
        XCTAssertEqual(parsed.schemes.map(\.name), ["Light", "Dark"])
    }

    func testRejectsOversizedInf() {
        let oversized = Data(repeating: 0x41, count: InfParser.maxFileSize + 1)
        XCTAssertThrowsError(try InfParser.parse(oversized)) { error in
            XCTAssertEqual(error as? InfParserError, .fileTooLarge(InfParser.maxFileSize + 1))
        }
    }

    // MARK: - FolderPackImporter Tests

    func testMissingInstallInfThrowsExplicitError() throws {
        let dir = try makeTempDir()
        try makeMinimalValidCUR().write(to: dir.appendingPathComponent("arrow.cur"))

        XCTAssertThrowsError(try FolderPackImporter.inspect(folderURL: dir)) { error in
            XCTAssertEqual(error as? FolderPackError, .missingInstallInf)
        }
    }

    func testCaseInsensitiveInfAndSubdirectoryResolution() throws {
        let dir = try makeTempDir()
        let sub = dir.appendingPathComponent("SubPack", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try makeMinimalValidCUR().write(to: sub.appendingPathComponent("NormalArrow.CUR"))
        try makeMinimalValidCUR(width: 24, height: 24).write(to: sub.appendingPathComponent("TextBeam.cur"))

        let inf = """
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","SubTest",,"%10%\\%CUR_DIR%\\subpack\\normalarrow.cur,,,,,%10%\\%CUR_DIR%\\SUBPACK\\textbeam.CUR"
        [Strings]
        CUR_DIR = "Cursors\\Sub"
        """
        try Data(inf.utf8).write(to: dir.appendingPathComponent("INSTALL.INF"))

        let inspection = try FolderPackImporter.inspect(folderURL: dir)
        XCTAssertEqual(inspection.infFileName, "INSTALL.INF")
        let outcome = try FolderPackImporter.importScheme(inspection.parseResult.schemes[0], from: inspection)
        XCTAssertEqual(outcome.imported.count, 2)
        XCTAssertTrue(outcome.hasNormalSelect)
        XCTAssertEqual(outcome.imported.map(\.role), [.arrow, .ibeam])
    }

    func testRejectsSymlinkInstallInf() throws {
        let outside = try makeTempDir()
        let outsideInf = outside.appendingPathComponent("real.inf")
        try Data("[Strings]\npointer=a.cur".utf8).write(to: outsideInf)

        let dir = try makeTempDir()
        try FileManager.default.createSymbolicLink(
            at: dir.appendingPathComponent("Install.inf"),
            withDestinationURL: outsideInf
        )

        XCTAssertThrowsError(try FolderPackImporter.inspect(folderURL: dir)) { error in
            guard case FolderPackError.unsafeInfFile = error else {
                return XCTFail("Expected unsafeInfFile, got \(error)")
            }
        }
    }

    func testBlocksTraversalAbsolutePathsEnvVarsAndOutsideSymlinks() throws {
        let outside = try makeTempDir()
        let secret = outside.appendingPathComponent("outside.cur")
        try makeMinimalValidCUR().write(to: secret)

        let dir = try makeTempDir()
        try makeMinimalValidCUR().write(to: dir.appendingPathComponent("good.cur"))
        try FileManager.default.createSymbolicLink(
            at: dir.appendingPathComponent("link.cur"),
            withDestinationURL: secret
        )

        let inf = """
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","SecurityTest",,"good.cur,..\\..\\outside.cur,C:\\Windows\\bad.cur,%TEMP%\\env.cur,link.cur,/etc/passwd"
        """
        try Data(inf.utf8).write(to: dir.appendingPathComponent("Install.inf"))

        let inspection = try FolderPackImporter.inspect(folderURL: dir)
        let outcome = try FolderPackImporter.importScheme(inspection.parseResult.schemes[0], from: inspection)

        XCTAssertEqual(outcome.imported.count, 1)
        XCTAssertEqual(outcome.imported[0].role, .arrow)
        XCTAssertEqual(outcome.skipped.count, 5)
        XCTAssertTrue(outcome.skipped.allSatisfy { $0.reason.contains("路径越界") })
    }

    func testPartialMissingAndMissingNormalSelectWarning() throws {
        let dir = try makeTempDir()
        try makeMinimalValidCUR().write(to: dir.appendingPathComponent("beam.cur"))

        let inf = """
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","Partial",,"missing_arrow.cur,,,,,beam.cur"
        """
        try Data(inf.utf8).write(to: dir.appendingPathComponent("Install.inf"))

        let inspection = try FolderPackImporter.inspect(folderURL: dir)
        let outcome = try FolderPackImporter.importScheme(inspection.parseResult.schemes[0], from: inspection)

        XCTAssertEqual(outcome.imported.count, 1)
        XCTAssertEqual(outcome.imported[0].role, .ibeam)
        XCTAssertFalse(outcome.hasNormalSelect)
        XCTAssertEqual(outcome.skipped.count, 1)
        XCTAssertTrue(outcome.warnings.contains { $0.contains("没有可应用的箭头") })
    }

    func testSharedFileWithinPackPrioritizesNormalSelect() throws {
        let dir = try makeTempDir()
        try makeMinimalValidCUR().write(to: dir.appendingPathComponent("shared.cur"))

        let inf = """
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","Shared",,"shared.cur,shared.cur"
        """
        try Data(inf.utf8).write(to: dir.appendingPathComponent("Install.inf"))

        let inspection = try FolderPackImporter.inspect(folderURL: dir)
        let outcome = try FolderPackImporter.importScheme(inspection.parseResult.schemes[0], from: inspection)

        XCTAssertEqual(outcome.imported.count, 1)
        XCTAssertEqual(outcome.imported[0].role, .arrow)
        XCTAssertEqual(outcome.skipped.count, 1)
        XCTAssertTrue(outcome.skipped[0].reason.contains("共用同一光标文件"))
    }

    func testCoreApplicableRolesBoundary() {
        XCTAssertEqual(CursorRole.coreApplicableRoles, [.arrow, .ibeam, .hand])
        XCTAssertEqual(CursorRole.systemApplicableRoles.count, 13)
        let nonNative: Set<CursorRole> = [.handwriting, .upArrow, .pin, .person]
        for role in CursorRole.allCases {
            if role == .arrow || role == .ibeam || role == .hand {
                XCTAssertTrue(role.isCoreApplicable, "\(role) should be core applicable")
            } else {
                XCTAssertFalse(role.isCoreApplicable, "\(role) should not be core applicable in Beta")
            }
            if nonNative.contains(role) {
                XCTAssertFalse(role.isSystemApplicable, "\(role) has no native macOS CGS key")
                XCTAssertFalse(role.isApplicableInMVP)
            } else {
                XCTAssertTrue(role.isSystemApplicable, "\(role) should be system applicable in v1.1")
                XCTAssertTrue(role.isApplicableInMVP)
            }
        }
    }
}
