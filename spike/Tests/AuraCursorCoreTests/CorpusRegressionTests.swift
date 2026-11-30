import CryptoKit
import Foundation
import XCTest
@testable import AuraCursorCore

/// PRD 6.3 / 附录 B.2 语料回归测试：
/// - 4 种输入形态（.cur / .ani / 文件夹+Install.inf / .zip）各 ≥5 个有效样本（总计 ≥20 个），成功率 ≥95% 且源文件哈希不变
/// - 负向安全语料 100% 安全拒绝/跳过，不崩溃、不越界写出、不遗留临时目录
final class CorpusRegressionTests: XCTestCase {

    // MARK: - Valid Corpus (20+ Samples Across 4 Formats)

    func testFourFormatValidCorpusAtLeast20SamplesWithUnchangedSourceHashes() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-corpus-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        var totalSamples = 0
        var passedSamples = 0

        // 1. Five .cur variants (16x16, 32x32, 48x48, 64x64, out-of-bounds hotspot fallback)
        let curSpecs: [(String, Int, Int, UInt16, UInt16)] = [
            ("cur-16.cur", 16, 16, 0, 0),
            ("cur-32.cur", 32, 32, 4, 4),
            ("cur-48.cur", 48, 48, 12, 8),
            ("cur-64.cur", 64, 64, 31, 31),
            ("cur-oob-hotspot.cur", 32, 32, 999, 999)
        ]
        for (name, w, h, hx, hy) in curSpecs {
            totalSamples += 1
            let fileURL = root.appendingPathComponent(name)
            let data = makeCUR(width: w, height: h, hotspotX: hx, hotspotY: hy)
            try data.write(to: fileURL)
            let beforeHash = sha256(fileURL)
            let parsed = try CurParser.parse(try Data(contentsOf: fileURL))
            XCTAssertEqual(parsed.primary.width, w)
            XCTAssertEqual(parsed.primary.height, h)
            XCTAssertEqual(sha256(fileURL), beforeHash, "source .cur must not be modified")
            passedSamples += 1
        }

        // 2. Five .ani variants (2-frame default rate, 4-frame custom rate, reordered seq, 6-frame, mixed-size)
        let aniSpecs: [(String, Int, [UInt32]?, [UInt32]?)] = [
            ("ani-2f-default.ani", 2, nil, nil),
            ("ani-4f-rate.ani", 4, [6, 6, 12, 6], nil),
            ("ani-3f-seq.ani", 3, [5, 5, 5, 5], [0, 2, 1, 2]),
            ("ani-6f-smooth.ani", 6, nil, nil),
            ("ani-2f-fast.ani", 2, [3, 3], nil)
        ]
        for (name, frames, rates, seq) in aniSpecs {
            totalSamples += 1
            let fileURL = root.appendingPathComponent(name)
            let data = makeANI(frameCount: frames, rates: rates, seq: seq)
            try data.write(to: fileURL)
            let beforeHash = sha256(fileURL)
            let parsed = try AniParser.parse(try Data(contentsOf: fileURL))
            XCTAssertGreaterThanOrEqual(parsed.frameCount, 2)
            XCTAssertEqual(sha256(fileURL), beforeHash, "source .ani must not be modified")
            passedSamples += 1
        }

        // 3. Five Install.inf folder packs (UTF-8, UTF-16LE BOM, multi-scheme, subdirectory, partial missing)
        for index in 1...5 {
            totalSamples += 1
            let folderURL = root.appendingPathComponent("folder-pack-\(index)", isDirectory: true)
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
            let subDir = folderURL.appendingPathComponent("cursors", isDirectory: true)
            if index == 4 {
                try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
                try makeCUR(width: 32, height: 32, hotspotX: 2, hotspotY: 2).write(to: subDir.appendingPathComponent("arrow.cur"))
                try makeCUR(width: 32, height: 32, hotspotX: 8, hotspotY: 16).write(to: subDir.appendingPathComponent("ibeam.cur"))
                try makeCUR(width: 32, height: 32, hotspotX: 6, hotspotY: 2).write(to: subDir.appendingPathComponent("hand.cur"))
            } else {
                try makeCUR(width: 32, height: 32, hotspotX: 2, hotspotY: 2).write(to: folderURL.appendingPathComponent("arrow.cur"))
                try makeCUR(width: 32, height: 32, hotspotX: 8, hotspotY: 16).write(to: folderURL.appendingPathComponent("ibeam.cur"))
                try makeANI(frameCount: 2, rates: [6, 6], seq: nil).write(to: folderURL.appendingPathComponent("hand.ani"))
            }

            let infText: String
            switch index {
            case 2:
                infText = """
                [Version]
                signature="$CHICAGO$"
                [DefaultInstall]
                AddReg = Scheme.Reg
                [Scheme.Reg]
                HKCU,"Control Panel\\Cursors\\Schemes","%SCHEME_NAME%",,"%pointer%, , , , %ibeam%, , , , , , , , , , %link%"
                [Strings]
                SCHEME_NAME = "UTF16Pack"
                pointer = "arrow.cur"
                ibeam = "ibeam.cur"
                link = "hand.ani"
                """
            case 3:
                infText = """
                [DefaultInstall]
                AddReg = Scheme.Reg
                [Scheme.Reg]
                HKCU,"Control Panel\\Cursors\\Schemes","SchemeA",,"arrow.cur,,,,ibeam.cur,,,,,,,,,,hand.ani"
                HKCU,"Control Panel\\Cursors\\Schemes","SchemeB",,"arrow.cur,,,,,,,,,,,,,,hand.ani"
                """
            case 4:
                infText = """
                [DefaultInstall]
                AddReg = Scheme.Reg
                [Scheme.Reg]
                HKCU,"Control Panel\\Cursors\\Schemes","SubDirPack",,"cursors\\arrow.cur,,,,cursors\\ibeam.cur,,,,,,,,,,cursors\\hand.cur"
                """
            case 5:
                infText = """
                [DefaultInstall]
                AddReg = Scheme.Reg
                [Scheme.Reg]
                HKCU,"Control Panel\\Cursors\\Schemes","PartialPack",,"arrow.cur,missing.cur,,,ibeam.cur,,,,,,,,,,hand.ani"
                """
            default:
                infText = """
                [DefaultInstall]
                AddReg = Scheme.Reg
                [Scheme.Reg]
                HKCU,"Control Panel\\Cursors\\Schemes","StandardPack",,"arrow.cur,,,,ibeam.cur,,,,,,,,,,hand.ani"
                """
            }

            let infURL = folderURL.appendingPathComponent("Install.inf")
            if index == 2 {
                var bom = Data([0xFF, 0xFE])
                bom.append(infText.data(using: .utf16LittleEndian)!)
                try bom.write(to: infURL)
            } else {
                try infText.data(using: .utf8)!.write(to: infURL)
            }

            let beforeHash = sha256(infURL)
            let inspection = try FolderPackImporter.inspect(folderURL: folderURL)
            let outcome = try FolderPackImporter.importScheme(inspection.parseResult.schemes[0], from: inspection)
            XCTAssertGreaterThanOrEqual(outcome.imported.count, 2)
            XCTAssertEqual(sha256(infURL), beforeHash, "source Install.inf must not be modified")
            passedSamples += 1
        }

        // 4. Five .zip packs (loose .cur, loose .ani, INF folder, nested folder with INF + __MACOSX, mixed INF + extra loose)
        for index in 1...5 {
            totalSamples += 1
            let zipURL = root.appendingPathComponent("zip-pack-\(index).zip")
            let curData = makeCUR(width: 32, height: 32, hotspotX: 3, hotspotY: 3)
            let aniData = makeANI(frameCount: 2, rates: [6, 6], seq: nil)
            let infData = """
            [DefaultInstall]
            AddReg = Scheme.Reg
            [Scheme.Reg]
            HKCU,"Control Panel\\Cursors\\Schemes","ZipPack\(index)",,"arrow.cur,,,,ibeam.cur,,,,,,,,,,hand.ani"
            """.data(using: .utf8)!

            let entries: [(String, Data)]
            switch index {
            case 1:
                entries = [("arrow.cur", curData)]
            case 2:
                entries = [("spin.ani", aniData)]
            case 3:
                entries = [("Install.inf", infData), ("arrow.cur", curData), ("ibeam.cur", curData), ("hand.ani", aniData)]
            case 4:
                entries = [
                    ("__MACOSX/._arrow.cur", Data([0x00, 0x05, 0x16, 0x07])),
                    ("PackRoot/Install.inf", infData),
                    ("PackRoot/arrow.cur", curData),
                    ("PackRoot/ibeam.cur", curData),
                    ("PackRoot/hand.ani", aniData)
                ]
            default:
                entries = [
                    ("Install.inf", infData),
                    ("arrow.cur", curData),
                    ("ibeam.cur", curData),
                    ("hand.ani", aniData),
                    ("bonus.cur", curData)
                ]
            }

            try buildStoredZip(entries: entries).write(to: zipURL)
            let beforeHash = sha256(zipURL)
            let inspection = try ZipPackImporter.inspect(zipURL: zipURL)
            let tempDir = inspection.temporaryDirectoryURL
            let primaryInf = inspection.infInspections.first
            let outcome = try ZipPackImporter.importContents(
                from: inspection,
                selectedInfInspection: primaryInf,
                selectedScheme: primaryInf?.parseResult.schemes.first
            )
            inspection.cleanup()
            XCTAssertFalse(FileManager.default.fileExists(atPath: tempDir.path), "ZIP temp directory must be cleaned up")
            XCTAssertGreaterThanOrEqual(outcome.schemeCursors.count + outcome.looseCursors.count, 1)
            XCTAssertEqual(sha256(zipURL), beforeHash, "source .zip must not be modified")
            passedSamples += 1
        }

        XCTAssertGreaterThanOrEqual(totalSamples, 20)
        XCTAssertEqual(passedSamples, totalSamples, "All \(totalSamples) valid corpus samples should pass")
    }

    // MARK: - Negative Security Corpus

    func testNegativeSecurityCorpusRejectsAllMaliciousOrCorruptInputsSafely() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-neg-corpus-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        // 1. Truncated & fake .cur
        XCTAssertThrowsError(try CurParser.parse(Data([0x00, 0x00, 0x02, 0x00])))
        XCTAssertThrowsError(try CurParser.parse(Data("not a cursor file".utf8)))

        // 2. Truncated & zero-frame .ani
        XCTAssertThrowsError(try AniParser.parse(Data("RIFF\u{08}\u{00}\u{00}\u{00}ACON".utf8)))

        // 3. Zip Slip traversal must be rejected without writing outside temp dir
        let slipZip = root.appendingPathComponent("zip-slip.zip")
        try buildStoredZip(entries: [("../escaped.cur", makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0))]).write(to: slipZip)
        XCTAssertThrowsError(try ZipPackImporter.inspect(zipURL: slipZip))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.deletingLastPathComponent().appendingPathComponent("escaped.cur").path))

        // 4. Encrypted ZIP rejected
        let encZip = root.appendingPathComponent("encrypted.zip")
        try buildStoredZip(entries: [("arrow.cur", makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0))], generalFlag: 0x0001).write(to: encZip)
        XCTAssertThrowsError(try ZipPackImporter.inspect(zipURL: encZip))

        // 5. Nested-only ZIP rejected
        let nestedZip = root.appendingPathComponent("nested-only.zip")
        let innerZip = buildStoredZip(entries: [("arrow.cur", makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0))])
        try buildStoredZip(entries: [("inner.zip", innerZip)]).write(to: nestedZip)
        XCTAssertThrowsError(try ZipPackImporter.inspect(zipURL: nestedZip))

        // 6. Install.inf path traversal & outside symlink rejected safely
        let badInfDir = root.appendingPathComponent("bad-inf-pack", isDirectory: true)
        try FileManager.default.createDirectory(at: badInfDir, withIntermediateDirectories: true)
        let outsideFile = root.appendingPathComponent("outside.cur")
        try makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0).write(to: outsideFile)
        try FileManager.default.createSymbolicLink(
            at: badInfDir.appendingPathComponent("sym.cur"),
            withDestinationURL: outsideFile
        )
        let maliciousInf = """
        [DefaultInstall]
        AddReg = Scheme.Reg
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","Evil",,"..\\outside.cur,,,,sym.cur"
        """
        try maliciousInf.data(using: .utf8)!.write(to: badInfDir.appendingPathComponent("Install.inf"))
        let badInspection = try FolderPackImporter.inspect(folderURL: badInfDir)
        XCTAssertThrowsError(try FolderPackImporter.importScheme(badInspection.parseResult.schemes[0], from: badInspection))

        // 7. Oversized ZIP extraction limit (Zip Bomb guard) rejected
        let bombZip = root.appendingPathComponent("bomb.zip")
        try buildStoredZip(entries: [("big.cur", makeCUR(width: 64, height: 64, hotspotX: 0, hotspotY: 0))]).write(to: bombZip)
        let tightLimits = ZipSecurityLimits(
            maxEntryCount: 200,
            maxTotalUncompressedBytes: 1024,
            maxCompressionRatio: 50
        )
        XCTAssertThrowsError(try ZipPackImporter.inspect(zipURL: bombZip, limits: tightLimits))
    }

    // MARK: - Minimal Binary Builders

    private func sha256(_ url: URL) -> String {
        let data = (try? Data(contentsOf: url)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func makeCUR(width: Int, height: Int, hotspotX: UInt16, hotspotY: UInt16) -> Data {
        let pixelBytes = width * height * 4
        let maskRowBytes = ((width + 31) / 32) * 4
        let maskBytes = maskRowBytes * height
        let imageSize = 40 + pixelBytes + maskBytes

        var d = Data()
        appendUInt16(&d, 0)
        appendUInt16(&d, 2) // CUR
        appendUInt16(&d, 1) // 1 image

        d.append(UInt8(width >= 256 ? 0 : width))
        d.append(UInt8(height >= 256 ? 0 : height))
        d.append(0)
        d.append(0)
        appendUInt16(&d, hotspotX)
        appendUInt16(&d, hotspotY)
        appendUInt32(&d, UInt32(imageSize))
        appendUInt32(&d, 22)

        // BITMAPINFOHEADER (40 bytes)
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

    private func makeANI(frameCount: Int, rates: [UInt32]?, seq: [UInt32]?) -> Data {
        var anih = Data()
        appendUInt32(&anih, 36)
        appendUInt32(&anih, UInt32(frameCount))
        appendUInt32(&anih, UInt32(seq?.count ?? frameCount))
        appendUInt32(&anih, 32)
        appendUInt32(&anih, 32)
        appendUInt32(&anih, 32)
        appendUInt32(&anih, 1)
        appendUInt32(&anih, 6)
        appendUInt32(&anih, 1 | (seq != nil ? 2 : 0))

        var body = Data("ACON".utf8)
        appendChunk(&body, tag: "anih", payload: anih)

        if let rates {
            var ratePayload = Data()
            for r in rates { appendUInt32(&ratePayload, r) }
            appendChunk(&body, tag: "rate", payload: ratePayload)
        }
        if let seq {
            var seqPayload = Data()
            for s in seq { appendUInt32(&seqPayload, s) }
            appendChunk(&body, tag: "seq ", payload: seqPayload)
        }

        var framPayload = Data("fram".utf8)
        let frameCUR = makeCUR(width: 32, height: 32, hotspotX: 4, hotspotY: 4)
        for _ in 0..<frameCount {
            appendChunk(&framPayload, tag: "icon", payload: frameCUR)
        }
        appendChunk(&body, tag: "LIST", payload: framPayload)

        var riff = Data("RIFF".utf8)
        appendUInt32(&riff, UInt32(body.count))
        riff.append(body)
        return riff
    }

    private func appendChunk(_ target: inout Data, tag: String, payload: Data) {
        target.append(Data(tag.utf8))
        appendUInt32(&target, UInt32(payload.count))
        target.append(payload)
        if payload.count % 2 == 1 { target.append(0) }
    }

    private func buildStoredZip(entries: [(String, Data)], generalFlag: UInt16 = 0x0800) -> Data {
        var archive = Data()
        var centralDir = Data()
        for (name, content) in entries {
            let nameData = Data(name.utf8)
            let localOffset = UInt32(archive.count)
            let crc = crc32(content)

            // Local file header
            appendUInt32(&archive, 0x04034B50)
            appendUInt16(&archive, 20)
            appendUInt16(&archive, generalFlag)
            appendUInt16(&archive, 0) // store
            appendUInt16(&archive, 0)
            appendUInt16(&archive, 0)
            appendUInt32(&archive, crc)
            appendUInt32(&archive, UInt32(content.count))
            appendUInt32(&archive, UInt32(content.count))
            appendUInt16(&archive, UInt16(nameData.count))
            appendUInt16(&archive, 0)
            archive.append(nameData)
            archive.append(content)

            // Central directory header
            appendUInt32(&centralDir, 0x02014B50)
            appendUInt16(&centralDir, 20)
            appendUInt16(&centralDir, 20)
            appendUInt16(&centralDir, generalFlag)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt32(&centralDir, crc)
            appendUInt32(&centralDir, UInt32(content.count))
            appendUInt32(&centralDir, UInt32(content.count))
            appendUInt16(&centralDir, UInt16(nameData.count))
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt32(&centralDir, 0)
            appendUInt32(&centralDir, localOffset)
            centralDir.append(nameData)
        }

        let cdOffset = UInt32(archive.count)
        archive.append(centralDir)

        // EOCD
        appendUInt32(&archive, 0x06054B50)
        appendUInt16(&archive, 0)
        appendUInt16(&archive, 0)
        appendUInt16(&archive, UInt16(entries.count))
        appendUInt16(&archive, UInt16(entries.count))
        appendUInt32(&archive, UInt32(centralDir.count))
        appendUInt32(&archive, cdOffset)
        appendUInt16(&archive, 0)
        return archive
    }

    private func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : (crc >> 1)
            }
        }
        return ~crc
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
