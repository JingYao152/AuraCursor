import Compression
import CoreFoundation
import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import AuraCursorCore

/// PRD 6.3 / 附录 B.2 及全 9 格式自动化语料回归测试：
/// - 保留既有 4 种输入形态（.cur / .ani / 文件夹+Install.inf / .zip）各 ≥5 个有效样本（总计 ≥20 个）基线
/// - 扩展覆盖全部 9 种输入格式（.cur / .ani / Install.inf 文件夹含 GB18030 / .zip 含矢量包 / .cape 多角色多倍率无损往返 / Linux Xcursor 静态动画与主题包 / PNG / 单帧与多帧 GIF / SVG 1x/2x/3x 矢量）
/// - 跨格式负向安全边界语料 100% 安全拒绝/跳过，严格断言源文件 SHA-256 不变、临时目录零泄漏、错误提示为可读中文
final class CorpusRegressionTests: XCTestCase {

    // MARK: - Baseline Valid Corpus (20+ Samples Across 4 Core Formats)

    func testFourFormatValidCorpusAtLeast20SamplesWithUnchangedSourceHashes() throws {
        let baselineZipTemps = currentZipTempDirectories()
        let root = try makeSandboxDirectory(prefix: "aura-corpus")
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

        // 2. Five .ani variants (2-frame default rate, 4-frame custom rate, reordered seq, 6-frame, fast 2-frame)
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
            defer { inspection.cleanup() }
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
        assertNoLeakedZipTempDirectories(baseline: baselineZipTemps)
    }

    // MARK: - Full 9-Format Corpus Regression & Lossless Round-Trip

    func testAllNineFormatsValidCorpusAndLosslessRoundTrip() throws {
        let baselineZipTemps = currentZipTempDirectories()
        let root = try makeSandboxDirectory(prefix: "aura-full9-corpus")
        defer { try? FileManager.default.removeItem(at: root) }

        var coveredFormats: Set<String> = []

        // Format 1: .cur (multi-scale 32 + 64 native representation)
        do {
            let curURL = root.appendingPathComponent("format1-multiscale.cur")
            let img1x = makeSolidImage(width: 32, height: 32, r: 47, g: 124, b: 246, a: 255)
            let img2x = makeSolidImage(width: 64, height: 64, r: 47, g: 124, b: 246, a: 255)
            let curData = try CapeParser.encodeMultiSizeCur(entries: [
                CapeParser.CurEncodeEntry(image: img1x, hotX: 4, hotY: 6),
                CapeParser.CurEncodeEntry(image: img2x, hotX: 8, hotY: 12)
            ])
            try curData.write(to: curURL)
            let beforeHash = sha256(curURL)

            let parsed = try CurParser.parse(try Data(contentsOf: curURL))
            let multi = parsed.multiScaleRepresentations()
            XCTAssertEqual(parsed.images.count, 2)
            XCTAssertTrue(multi.hasNativeMultiScale)
            XCTAssertEqual(multi.base.width, 32)
            XCTAssertEqual(multi.base.hotspot, CGPoint(x: 4, y: 6))
            let img2xDecoded = try XCTUnwrap(multi.nativeAdditionalImages.first)
            XCTAssertEqual(img2xDecoded.width, 64)
            let px1x = samplePixelRGBA(multi.base.image, x: 16, y: 16)
            let px2x = samplePixelRGBA(img2xDecoded, x: 32, y: 32)
            XCTAssertEqual(px1x.r, 47, accuracy: 2)
            XCTAssertEqual(px1x.g, 124, accuracy: 2)
            XCTAssertEqual(px1x.b, 246, accuracy: 2)
            XCTAssertEqual(px1x.a, 255)
            XCTAssertEqual(px2x.r, 47, accuracy: 2)
            XCTAssertEqual(px2x.b, 246, accuracy: 2)
            XCTAssertEqual(px2x.a, 255)
            XCTAssertEqual(sha256(curURL), beforeHash, "source .cur hash must remain unchanged")
            coveredFormats.insert("cur")
        }

        // Format 2: .ani (4-frame animated cursor with custom jiffies & seq)
        do {
            let aniURL = root.appendingPathComponent("format2-animated.ani")
            let aniData = makeANI(frameCount: 4, rates: [4, 8, 4, 8], seq: [0, 1, 2, 3])
            try aniData.write(to: aniURL)
            let beforeHash = sha256(aniURL)

            let parsed = try AniParser.parse(try Data(contentsOf: aniURL))
            XCTAssertEqual(parsed.frameCount, 4)
            XCTAssertEqual(parsed.rateJiffies, [4, 8, 4, 8])
            XCTAssertEqual(sha256(aniURL), beforeHash, "source .ani hash must remain unchanged")
            coveredFormats.insert("ani")
        }

        // Format 3: GB18030 Chinese Install.inf folder pack
        do {
            let gbFolder = root.appendingPathComponent("format3-gb18030-pack", isDirectory: true)
            let cursorSub = gbFolder.appendingPathComponent("指针素材", isDirectory: true)
            try FileManager.default.createDirectory(at: cursorSub, withIntermediateDirectories: true)

            let arrowURL = cursorSub.appendingPathComponent("极光箭头.cur")
            let ibeamURL = cursorSub.appendingPathComponent("ibeam.cur")
            let handURL = cursorSub.appendingPathComponent("hand.ani")
            try makeCUR(width: 32, height: 32, hotspotX: 3, hotspotY: 2).write(to: arrowURL)
            try makeCUR(width: 32, height: 32, hotspotX: 16, hotspotY: 16).write(to: ibeamURL)
            try makeANI(frameCount: 3, rates: [6, 6, 6], seq: nil).write(to: handURL)

            let gbInfText = """
            ; 极光光标中文 GB18030 安装配置
            [Version]
            signature="$CHICAGO$"

            [DefaultInstall]
            AddReg = Scheme.Reg

            [RunOnce]
            cmd /c echo ignored

            [Scheme.Reg]
            HKCU,"Control Panel\\Cursors\\Schemes","%SCHEME_NAME%",,"%10%\\%CUR_DIR%\\指针素材\\%pointer%,,,,,%10%\\%CUR_DIR%\\指针素材\\%text%,,,,,,,,,%10%\\%CUR_DIR%\\指针素材\\%link%"

            [Strings]
            CUR_DIR = "Cursors\\极光"
            SCHEME_NAME = "极光星尘主题"
            pointer = "极光箭头.cur"
            text = "ibeam.cur"
            link = "hand.ani"
            """

            let gbEncodingRaw = CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            )
            let gbData = try XCTUnwrap(gbInfText.data(using: String.Encoding(rawValue: gbEncodingRaw)))
            // Ensure bytes are NOT valid UTF-8 so InfParser exercises the GB18030 path
            XCTAssertNil(String(data: gbData, encoding: .utf8), "GB18030 fixture must not accidentally be valid UTF-8")

            let infURL = gbFolder.appendingPathComponent("Install.inf")
            try gbData.write(to: infURL)

            let trackedHashes = [infURL, arrowURL, ibeamURL, handURL].map { ($0, sha256($0)) }
            let inspection = try FolderPackImporter.inspect(folderURL: gbFolder)
            XCTAssertEqual(inspection.parseResult.encodingName, "GB18030 (ANSI)")
            XCTAssertEqual(inspection.parseResult.schemes.count, 1)
            XCTAssertEqual(inspection.parseResult.schemes[0].name, "极光星尘主题")
            XCTAssertTrue(inspection.parseResult.warnings.contains { $0.contains("RunOnce") })

            let outcome = try FolderPackImporter.importScheme(inspection.parseResult.schemes[0], from: inspection)
            XCTAssertEqual(outcome.schemeName, "极光星尘主题")
            XCTAssertTrue(outcome.hasNormalSelect)
            XCTAssertEqual(Set(outcome.imported.map(\.role)), Set([.arrow, .ibeam, .hand]))
            XCTAssertTrue(outcome.skipped.isEmpty)

            for (url, expected) in trackedHashes {
                XCTAssertEqual(sha256(url), expected, "GB18030 pack source file \(url.lastPathComponent) must not be modified")
            }
            coveredFormats.insert("inf-folder-gb18030")
        }

        // Format 4: .zip pack containing SVG vector cursors + loose .cur + __MACOSX noise
        do {
            let zipURL = root.appendingPathComponent("format4-vector-pack.zip")
            let arrowSvg = Data(makeSampleArrowSVG(hotspotX: 6, hotspotY: 4).utf8)
            let handSvg = Data(makeSampleLargeIconSVG().utf8)
            let looseCur = makeCUR(width: 32, height: 32, hotspotX: 5, hotspotY: 5)
            try buildZip(entries: [
                ZipEntrySpec(name: "VectorPack/arrow.svg", data: arrowSvg, deflate: true),
                ZipEntrySpec(name: "VectorPack/hand.svg", data: handSvg, deflate: true),
                ZipEntrySpec(name: "VectorPack/classic.cur", data: looseCur, deflate: true),
                ZipEntrySpec(name: "__MACOSX/VectorPack/._arrow.svg", data: Data([0, 5, 22, 7]), deflate: false)
            ]).write(to: zipURL)
            let beforeHash = sha256(zipURL)

            let inspection = try ZipPackImporter.inspect(zipURL: zipURL)
            let tempDir = inspection.temporaryDirectoryURL
            defer { inspection.cleanup() }
            let outcome = try ZipPackImporter.importContents(from: inspection)
            inspection.cleanup()

            XCTAssertFalse(FileManager.default.fileExists(atPath: tempDir.path), "ZIP temp dir must be removed on cleanup")
            XCTAssertEqual(outcome.looseCursors.count, 3)
            XCTAssertEqual(outcome.looseCursors.filter(\.isVector).count, 2)
            XCTAssertTrue(outcome.skipped.isEmpty)
            XCTAssertEqual(sha256(zipURL), beforeHash, "source .zip hash must remain unchanged")
            coveredFormats.insert("zip")
        }

        // Format 5: .cape multi-role multi-scale export/import lossless round-trip + legacy/S-variant keys
        do {
            let arrow1x = makeSolidImage(width: 32, height: 32, r: 30, g: 144, b: 255, a: 255)
            let arrow2x = makeSolidImage(width: 64, height: 64, r: 30, g: 144, b: 255, a: 255)
            let ibeam1x = makeSolidImage(width: 32, height: 32, r: 220, g: 225, b: 235, a: 255)
            let ibeam2x = makeSolidImage(width: 64, height: 64, r: 220, g: 225, b: 235, a: 255)
            let hand1x = makeSolidImage(width: 32, height: 32, r: 139, g: 92, b: 246, a: 255)
            let hand2x = makeSolidImage(width: 64, height: 64, r: 139, g: 92, b: 246, a: 255)
            let sizeNS1x = makeSolidImage(width: 32, height: 32, r: 34, g: 197, b: 94, a: 255)
            let waitSheet = makeVerticalSpriteSheet(frameWidth: 32, frameHeight: 32, frameColors: [
                (255, 64, 64, 255),
                (64, 200, 120, 255),
                (64, 128, 255, 255)
            ])

            let exportedData = try CapeExporter.export(
                capeName: "AuraFullRoundTrip",
                author: "AuraCorpusSuite",
                roles: [
                    CapeExportRoleInput(
                        role: .arrow,
                        hotspot: CGPoint(x: 4, y: 5),
                        frameCount: 1,
                        frameDuration: 0,
                        pointsWidth: 32,
                        pointsHeight: 32,
                        representations: [arrow1x, arrow2x]
                    ),
                    CapeExportRoleInput(
                        role: .ibeam,
                        hotspot: CGPoint(x: 16, y: 15),
                        frameCount: 1,
                        frameDuration: 0,
                        pointsWidth: 32,
                        pointsHeight: 32,
                        representations: [ibeam1x, ibeam2x]
                    ),
                    CapeExportRoleInput(
                        role: .hand,
                        hotspot: CGPoint(x: 11, y: 3),
                        frameCount: 1,
                        frameDuration: 0,
                        pointsWidth: 32,
                        pointsHeight: 32,
                        representations: [hand1x, hand2x]
                    ),
                    CapeExportRoleInput(
                        role: .sizeNS,
                        hotspot: CGPoint(x: 16, y: 16),
                        frameCount: 1,
                        frameDuration: 0,
                        pointsWidth: 32,
                        pointsHeight: 32,
                        representations: [sizeNS1x]
                    ),
                    CapeExportRoleInput(
                        role: .wait,
                        hotspot: CGPoint(x: 15, y: 15),
                        frameCount: 3,
                        frameDuration: 0.1,
                        pointsWidth: 32,
                        pointsHeight: 32,
                        representations: [waitSheet]
                    )
                ]
            )

            let capeURL = root.appendingPathComponent("format5-roundtrip.cape")
            try exportedData.write(to: capeURL)
            let beforeHash = sha256(capeURL)

            // First import pass
            let pass1 = try CapeParser.parse(try Data(contentsOf: capeURL))
            XCTAssertEqual(pass1.capeName, "AuraFullRoundTrip")
            XCTAssertEqual(pass1.author, "AuraCorpusSuite")
            XCTAssertEqual(pass1.cursors.count, 5)
            XCTAssertTrue(pass1.skipped.isEmpty)

            // Reconstruct export inputs from pass1 and re-export -> re-parse to assert lossless round-trip
            var reexportInputs: [CapeExportRoleInput] = []
            for cursor in pass1.cursors {
                let role = try XCTUnwrap(cursor.role)
                if cursor.isAnimated {
                    let ani = try AniParser.parse(cursor.data)
                    XCTAssertEqual(ani.frameCount, 3)
                    XCTAssertEqual(ani.hotspot, CGPoint(x: 15, y: 15))
                    XCTAssertEqual(ani.totalDuration, 0.3, accuracy: 0.05)
                    let rebuiltSheet = stitchVerticalSpriteSheet(frames: ani.frames.map(\.image))
                    reexportInputs.append(CapeExportRoleInput(
                        role: role,
                        hotspot: ani.hotspot,
                        frameCount: ani.frameCount,
                        frameDuration: ani.frames[0].delay,
                        pointsWidth: ani.width,
                        pointsHeight: ani.height,
                        representations: [rebuiltSheet]
                    ))
                } else {
                    let cur = try CurParser.parse(cursor.data)
                    if role == .arrow || role == .ibeam || role == .hand {
                        XCTAssertEqual(cur.images.count, 2, "\(role) should preserve both 1x and 2x representations")
                        XCTAssertEqual(cur.images.map(\.width).sorted(), [32, 64])
                    }
                    let baseImage = cur.images.min(by: { $0.width < $1.width })!
                    reexportInputs.append(CapeExportRoleInput(
                        role: role,
                        hotspot: baseImage.hotspot,
                        frameCount: 1,
                        frameDuration: 0,
                        pointsWidth: baseImage.width,
                        pointsHeight: baseImage.height,
                        representations: cur.images.map(\.image)
                    ))
                }
            }

            let reexportedData = try CapeExporter.export(
                capeName: pass1.capeName,
                author: pass1.author ?? "AuraCursor",
                roles: reexportInputs
            )
            let pass2 = try CapeParser.parse(reexportedData)
            XCTAssertEqual(pass2.capeName, pass1.capeName)
            XCTAssertEqual(pass2.author, pass1.author)
            XCTAssertEqual(Set(pass2.cursors.compactMap(\.role)), Set([.arrow, .ibeam, .hand, .sizeNS, .wait]))

            let arrowPass2 = try XCTUnwrap(pass2.cursors.first { $0.role == .arrow })
            let arrowCur2 = try CurParser.parse(arrowPass2.data)
            XCTAssertEqual(arrowCur2.images.count, 2)
            XCTAssertEqual(arrowCur2.images[0].hotspot, CGPoint(x: 4, y: 5))
            XCTAssertEqual(arrowCur2.images[1].hotspot, CGPoint(x: 8, y: 10))
            let centerArrowPx = samplePixelRGBA(arrowCur2.images[0].image, x: 16, y: 16)
            XCTAssertEqual(centerArrowPx.r, 30, accuracy: 2)
            XCTAssertEqual(centerArrowPx.g, 144, accuracy: 2)
            XCTAssertEqual(centerArrowPx.b, 255, accuracy: 2)
            XCTAssertEqual(centerArrowPx.a, 255)
            let centerArrow2xPx = samplePixelRGBA(arrowCur2.images[1].image, x: 32, y: 32)
            XCTAssertEqual(centerArrow2xPx.r, 30, accuracy: 2)
            XCTAssertEqual(centerArrow2xPx.g, 144, accuracy: 2)
            XCTAssertEqual(centerArrow2xPx.b, 255, accuracy: 2)
            XCTAssertEqual(centerArrow2xPx.a, 255)

            let waitPass2 = try XCTUnwrap(pass2.cursors.first { $0.role == .wait })
            let waitAni2 = try AniParser.parse(waitPass2.data)
            XCTAssertEqual(waitAni2.frameCount, 3)
            XCTAssertEqual(waitAni2.hotspot, CGPoint(x: 15, y: 15))
            XCTAssertEqual(waitAni2.totalDuration, 0.3, accuracy: 0.05)
            XCTAssertEqual(waitAni2.frames[0].delay, 0.1, accuracy: 0.02)
            let frame0Px = samplePixelRGBA(waitAni2.frames[0].image, x: 16, y: 16)
            let frame1Px = samplePixelRGBA(waitAni2.frames[1].image, x: 16, y: 16)
            let frame2Px = samplePixelRGBA(waitAni2.frames[2].image, x: 16, y: 16)
            XCTAssertEqual(frame0Px.r, 255, accuracy: 2)
            XCTAssertEqual(frame1Px.g, 200, accuracy: 2)
            XCTAssertEqual(frame2Px.b, 255, accuracy: 2)

            // Also verify legacy & S-variant key mapping on a separate .cape file
            let legacyCapeURL = root.appendingPathComponent("format5-legacy-keys.cape")
            let arrowPng = try XCTUnwrap(CapeParser.pngData(from: arrow1x))
            let legacyPlist: [String: Any] = [
                "CapeName": "LegacyKeysCape",
                "Cursors": [
                    "com.apple.coregraphics.ArrowS": [
                        "FrameCount": 1, "FrameDuration": 0.0,
                        "HotSpotX": 2.0, "HotSpotY": 3.0,
                        "PointsWide": 32.0, "PointsHigh": 32.0,
                        "Representations": [arrowPng]
                    ],
                    "PointingHand": [
                        "FrameCount": 1, "FrameDuration": 0.0,
                        "HotSpotX": 6.0, "HotSpotY": 1.0,
                        "PointsWide": 32.0, "PointsHigh": 32.0,
                        "Representations": [arrowPng]
                    ],
                    "ResizeNorthSouth": [
                        "FrameCount": 1, "FrameDuration": 0.0,
                        "HotSpotX": 16.0, "HotSpotY": 16.0,
                        "PointsWide": 32.0, "PointsHigh": 32.0,
                        "Representations": [arrowPng]
                    ]
                ]
            ]
            let legacyData = try PropertyListSerialization.data(fromPropertyList: legacyPlist, format: .xml, options: 0)
            try legacyData.write(to: legacyCapeURL)
            let legacyHash = sha256(legacyCapeURL)
            let legacyParsed = try CapeParser.parse(try Data(contentsOf: legacyCapeURL))
            XCTAssertEqual(Set(legacyParsed.cursors.compactMap(\.role)), Set([.arrow, .hand, .sizeNS]))

            XCTAssertEqual(sha256(capeURL), beforeHash, "source .cape hash must remain unchanged")
            XCTAssertEqual(sha256(legacyCapeURL), legacyHash, "legacy .cape hash must remain unchanged")
            coveredFormats.insert("cape")
        }

        // Format 6: Linux Xcursor (static multi-size, animated multi-frame, full theme directory with aliases)
        do {
            let themeDir = root.appendingPathComponent("format6-xcursor-theme", isDirectory: true)
            let cursorsDir = themeDir.appendingPathComponent("cursors", isDirectory: true)
            try FileManager.default.createDirectory(at: cursorsDir, withIntermediateDirectories: true)

            let indexURL = themeDir.appendingPathComponent("index.theme")
            try Data("[Icon Theme]\nName=AuraXcursorTheme\nComment=Corpus Test\n".utf8).write(to: indexURL)

            // Static multi-size left_ptr (24px, 32px, 64px) with distinct hotspots + illegal premultiplied channel clamped
            let staticXcur = makeSyntheticXcursor(chunks: [
                (nominal: 24, width: 24, height: 24, hotX: 2, hotY: 3, delayMs: 0, r: 255, g: 120, b: 60, a: 200),
                (nominal: 32, width: 32, height: 32, hotX: 4, hotY: 5, delayMs: 0, r: 255, g: 255, b: 255, a: 255),
                (nominal: 64, width: 64, height: 64, hotX: 9, hotY: 11, delayMs: 0, r: 0, g: 180, b: 255, a: 255)
            ])
            // Animated multi-frame watch (both 32px and 96px -> parser chooses 32px logical size)
            let animatedXcur = makeSyntheticXcursor(chunks: [
                (nominal: 32, width: 32, height: 32, hotX: 16, hotY: 16, delayMs: 60, r: 255, g: 0, b: 0, a: 255),
                (nominal: 32, width: 32, height: 32, hotX: 16, hotY: 16, delayMs: 80, r: 0, g: 255, b: 0, a: 255),
                (nominal: 32, width: 32, height: 32, hotX: 16, hotY: 16, delayMs: 0, r: 0, g: 0, b: 255, a: 255),
                (nominal: 32, width: 32, height: 32, hotX: 16, hotY: 16, delayMs: 100, r: 255, g: 255, b: 0, a: 255),
                (nominal: 96, width: 96, height: 96, hotX: 48, hotY: 48, delayMs: 60, r: 255, g: 0, b: 0, a: 255),
                (nominal: 96, width: 96, height: 96, hotX: 48, hotY: 48, delayMs: 80, r: 0, g: 255, b: 0, a: 255)
            ])
            let handXcur = makeSyntheticXcursor(chunks: [
                (nominal: 32, width: 32, height: 32, hotX: 10, hotY: 2, delayMs: 0, r: 100, g: 200, b: 255, a: 255)
            ])

            let leftPtrURL = cursorsDir.appendingPathComponent("left_ptr")
            let watchURL = cursorsDir.appendingPathComponent("watch")
            let hand2URL = cursorsDir.appendingPathComponent("hand2")
            try staticXcur.write(to: leftPtrURL)
            try animatedXcur.write(to: watchURL)
            try handXcur.write(to: hand2URL)

            // Intra-directory alias symlinks should deduplicate without duplicating imported cursors
            try FileManager.default.createSymbolicLink(
                atPath: cursorsDir.appendingPathComponent("default").path,
                withDestinationPath: "left_ptr"
            )
            try FileManager.default.createSymbolicLink(
                atPath: cursorsDir.appendingPathComponent("pointer").path,
                withDestinationPath: "hand2"
            )

            let trackedHashes = [indexURL, leftPtrURL, watchURL, hand2URL].map { ($0, sha256($0)) }
            XCTAssertTrue(XcursorThemeImporter.looksLikeXcursorThemeFolder(themeDir))
            let outcome = try XcursorThemeImporter.importTheme(from: themeDir)
            XCTAssertEqual(outcome.themeName, "AuraXcursorTheme")
            XCTAssertEqual(outcome.cursors.count, 3)
            XCTAssertTrue(outcome.skipped.isEmpty)

            let arrowCursor = try XCTUnwrap(outcome.cursors.first { $0.role == .arrow })
            XCTAssertFalse(arrowCursor.isAnimated)
            let arrowCur = try CurParser.parse(arrowCursor.data)
            XCTAssertEqual(arrowCur.images.count, 3)
            XCTAssertEqual(arrowCur.images.map(\.width).sorted(), [24, 32, 64])
            let img24 = try XCTUnwrap(arrowCur.images.first { $0.width == 24 })
            let px24 = samplePixelRGBA(img24.image, x: 12, y: 12)
            XCTAssertGreaterThan(px24.a, 0)
            XCTAssertLessThanOrEqual(px24.r, px24.a, "Illegal premultiplied Xcursor red channel must be safely clamped to alpha")
            XCTAssertLessThanOrEqual(px24.g, px24.a)
            XCTAssertLessThanOrEqual(px24.b, px24.a)

            let waitCursor = try XCTUnwrap(outcome.cursors.first { $0.role == .wait })
            XCTAssertTrue(waitCursor.isAnimated)
            let waitAni = try AniParser.parse(waitCursor.data)
            XCTAssertEqual(waitAni.frameCount, 4)
            XCTAssertEqual(waitAni.width, 32)
            XCTAssertTrue(waitAni.rateJiffies.allSatisfy { $0 >= 1 })

            for (url, expected) in trackedHashes {
                XCTAssertEqual(sha256(url), expected, "Xcursor theme source \(url.lastPathComponent) must not be modified")
            }

            // Also verify flat Xcursor directory (no cursors/ subdir)
            let flatDir = root.appendingPathComponent("format6-xcursor-flat", isDirectory: true)
            try FileManager.default.createDirectory(at: flatDir, withIntermediateDirectories: true)
            let flatArrowURL = flatDir.appendingPathComponent("left_ptr")
            try staticXcur.write(to: flatArrowURL)
            let flatHash = sha256(flatArrowURL)
            XCTAssertTrue(XcursorThemeImporter.looksLikeXcursorThemeFolder(flatDir))
            let flatOutcome = try XcursorThemeImporter.importTheme(from: flatDir)
            XCTAssertEqual(flatOutcome.cursors.count, 1)
            XCTAssertEqual(sha256(flatArrowURL), flatHash)
            coveredFormats.insert("xcursor")
        }

        // Format 7: PNG (small <=64px, high-res >64px auto 1x+2x, extreme aspect ratio, transparent alpha)
        do {
            let pngSpecs: [(String, Int, Int, UInt8, Int)] = [
                ("png-32.png", 32, 32, 255, 1),
                ("png-128-hidpi.png", 128, 128, 255, 2),
                ("png-256-alpha.png", 256, 256, 160, 2),
                ("png-extreme-aspect.png", 256, 8, 255, 2)
            ]
            for (name, w, h, alpha, expectedImages) in pngSpecs {
                let pngURL = root.appendingPathComponent(name)
                let pngData = try makePngData(width: w, height: h, r: 47, g: 124, b: 246, a: alpha)
                try pngData.write(to: pngURL)
                let beforeHash = sha256(pngURL)

                let converted = try MediaCursorConverter.convert(try Data(contentsOf: pngURL), baseName: name.replacingOccurrences(of: ".png", with: ""))
                XCTAssertFalse(converted.isAnimated)
                XCTAssertTrue(converted.fileName.hasSuffix(".cur"))
                let cur = try CurParser.parse(converted.data)
                XCTAssertEqual(cur.images.count, expectedImages)
                XCTAssertGreaterThanOrEqual(cur.images[0].width, 1)
                XCTAssertGreaterThanOrEqual(cur.images[0].height, 1)
                if alpha < 255 {
                    let semiPx = samplePixelRGBA(cur.images[0].image, x: cur.images[0].width / 2, y: cur.images[0].height / 2)
                    XCTAssertGreaterThan(semiPx.a, 100, "Semi-transparent PNG alpha must be preserved")
                    XCTAssertLessThan(semiPx.a, 220, "Semi-transparent PNG alpha must not flatten to opaque")
                }
                XCTAssertEqual(sha256(pngURL), beforeHash, "source PNG \(name) must not be modified")
            }
            coveredFormats.insert("png")
        }

        // Format 8: GIF (single-frame static, multi-frame square, variable/zero delay, non-square)
        do {
            // Single-frame GIF -> static .cur
            let stillURL = root.appendingPathComponent("gif-still.gif")
            try makeGifData(width: 32, height: 32, delays: [0.1]).write(to: stillURL)
            let stillHash = sha256(stillURL)
            let stillConverted = try MediaCursorConverter.convert(try Data(contentsOf: stillURL), baseName: "still")
            XCTAssertFalse(stillConverted.isAnimated)
            XCTAssertTrue(stillConverted.fileName.hasSuffix(".cur"))
            _ = try CurParser.parse(stillConverted.data)
            XCTAssertEqual(sha256(stillURL), stillHash)

            // Multi-frame square 64x64 -> 48x48 .ani
            let animURL = root.appendingPathComponent("gif-4f.gif")
            try makeGifData(width: 64, height: 64, delays: [0.05, 0.1, 0.0, 0.15]).write(to: animURL)
            let animHash = sha256(animURL)
            let animConverted = try MediaCursorConverter.convert(try Data(contentsOf: animURL), baseName: "spin")
            XCTAssertTrue(animConverted.isAnimated)
            XCTAssertTrue(animConverted.fileName.hasSuffix(".ani"))
            let ani = try AniParser.parse(animConverted.data)
            XCTAssertEqual(ani.frameCount, 4)
            XCTAssertEqual(ani.width, 48)
            XCTAssertEqual(ani.height, 48)
            XCTAssertTrue(ani.rateJiffies.allSatisfy { $0 >= 1 })
            XCTAssertEqual(sha256(animURL), animHash)

            // Non-square multi-frame 96x48 -> 48x24 .ani
            let rectGifURL = root.appendingPathComponent("gif-rect.gif")
            try makeGifData(width: 96, height: 48, delays: [0.08, 0.08, 0.08]).write(to: rectGifURL)
            let rectHash = sha256(rectGifURL)
            let rectConverted = try MediaCursorConverter.convert(try Data(contentsOf: rectGifURL), baseName: "banner")
            XCTAssertTrue(rectConverted.isAnimated)
            let rectAni = try AniParser.parse(rectConverted.data)
            XCTAssertEqual(rectAni.frameCount, 3)
            XCTAssertEqual(rectAni.width, 48)
            XCTAssertEqual(rectAni.height, 24)
            XCTAssertEqual(sha256(rectGifURL), rectHash)

            coveredFormats.insert("gif")
        }

        // Format 9: SVG (1x/2x/3x multi-scale vector rendering, declared hotspot, SVGO arcs, non-square)
        do {
            let arrowSvgURL = root.appendingPathComponent("svg-arrow.svg")
            try Data(makeSampleArrowSVG(hotspotX: 8, hotspotY: 4).utf8).write(to: arrowSvgURL)
            let arrowHash = sha256(arrowSvgURL)
            let arrowData = try Data(contentsOf: arrowSvgURL)
            XCTAssertTrue(SvgParser.looksLikeSVG(arrowData))
            let arrowSvg = try SvgParser.parse(arrowData)
            XCTAssertEqual(arrowSvg.defaultHotspot(for: 32), CGPoint(x: 4, y: 2))
            let arrowMulti = try arrowSvg.renderMultiScale(logicalSize: 32)
            XCTAssertEqual(arrowMulti.image1x.width, 32)
            XCTAssertEqual(arrowMulti.image2x.width, 64)
            XCTAssertEqual(arrowMulti.image3x.width, 96)
            XCTAssertTrue(hasVisiblePixels(arrowMulti.image1x))
            XCTAssertTrue(hasVisiblePixels(arrowMulti.image2x))
            XCTAssertTrue(hasVisiblePixels(arrowMulti.image3x))
            XCTAssertEqual(sha256(arrowSvgURL), arrowHash)

            let largeSvgURL = root.appendingPathComponent("svg-svgo-512.svg")
            try Data(makeSampleLargeIconSVG().utf8).write(to: largeSvgURL)
            let largeHash = sha256(largeSvgURL)
            let largeSvg = try SvgParser.parse(try Data(contentsOf: largeSvgURL))
            for preset in SvgFile.presetLogicalSizes {
                let rendered = try largeSvg.renderMultiScale(logicalSize: preset)
                XCTAssertEqual(rendered.image1x.width, preset)
                XCTAssertEqual(rendered.image2x.width, preset * 2)
                XCTAssertEqual(rendered.image3x.width, preset * 3)
                XCTAssertTrue(hasVisiblePixels(rendered.image2x))
            }
            XCTAssertEqual(sha256(largeSvgURL), largeHash)

            let tallSvgURL = root.appendingPathComponent("svg-nonsquare.svg")
            let tallSvgMarkup = """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 96">
              <rect x="8" y="8" width="32" height="80" rx="8" fill="#8b5cf6" stroke="#ffffff" stroke-width="2" />
            </svg>
            """
            try Data(tallSvgMarkup.utf8).write(to: tallSvgURL)
            let tallHash = sha256(tallSvgURL)
            let tallSvg = try SvgParser.parse(try Data(contentsOf: tallSvgURL))
            let tallMulti = try tallSvg.renderMultiScale(logicalSize: 32)
            XCTAssertEqual(tallMulti.image1x.width, 16)
            XCTAssertEqual(tallMulti.image1x.height, 32)
            XCTAssertEqual(tallMulti.image2x.width, 32)
            XCTAssertEqual(tallMulti.image2x.height, 64)
            XCTAssertEqual(tallMulti.image3x.width, 48)
            XCTAssertEqual(tallMulti.image3x.height, 96)
            XCTAssertTrue(hasVisiblePixels(tallMulti.image3x))
            XCTAssertEqual(sha256(tallSvgURL), tallHash)

            coveredFormats.insert("svg")
        }

        XCTAssertEqual(
            coveredFormats,
            Set(["cur", "ani", "inf-folder-gb18030", "zip", "cape", "xcursor", "png", "gif", "svg"]),
            "Full corpus regression must cover all 9 input formats"
        )
        assertNoLeakedZipTempDirectories(baseline: baselineZipTemps)
    }

    // MARK: - Baseline Negative Security Corpus

    func testNegativeSecurityCorpusRejectsAllMaliciousOrCorruptInputsSafely() throws {
        let baselineZipTemps = currentZipTempDirectories()
        let root = try makeSandboxDirectory(prefix: "aura-neg-corpus")
        defer { try? FileManager.default.removeItem(at: root) }

        // 1. Truncated & fake .cur (disk-backed SHA-256 verified)
        try verifyNegativeFileImmutable(
            at: root.appendingPathComponent("trunc-base.cur"),
            payload: Data([0x00, 0x00, 0x02, 0x00]),
            context: "truncated .cur"
        ) { try CurParser.parse($0) }
        try verifyNegativeFileImmutable(
            at: root.appendingPathComponent("fake-base.cur"),
            payload: Data("not a cursor file".utf8),
            context: "fake .cur"
        ) { try CurParser.parse($0) }

        // 2. Truncated & zero-frame .ani (disk-backed SHA-256 verified)
        try verifyNegativeFileImmutable(
            at: root.appendingPathComponent("trunc-base.ani"),
            payload: Data("RIFF\u{08}\u{00}\u{00}\u{00}ACON".utf8),
            context: "truncated .ani"
        ) { try AniParser.parse($0) }

        // 3. Zip Slip traversal must be rejected without writing outside temp dir
        let slipZip = root.appendingPathComponent("zip-slip.zip")
        try buildStoredZip(entries: [("../escaped.cur", makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0))]).write(to: slipZip)
        let slipHash = sha256(slipZip)
        assertThrowsReadableChineseError(try ZipPackImporter.inspect(zipURL: slipZip), context: "zip slip")
        XCTAssertEqual(sha256(slipZip), slipHash)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.deletingLastPathComponent().appendingPathComponent("escaped.cur").path))

        // 4. Encrypted ZIP rejected
        let encZip = root.appendingPathComponent("encrypted.zip")
        try buildStoredZip(entries: [("arrow.cur", makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0))], generalFlag: 0x0001).write(to: encZip)
        let encHash = sha256(encZip)
        assertThrowsReadableChineseError(try ZipPackImporter.inspect(zipURL: encZip), context: "encrypted zip")
        XCTAssertEqual(sha256(encZip), encHash)

        // 5. Nested-only ZIP rejected
        let nestedZip = root.appendingPathComponent("nested-only.zip")
        let innerZip = buildStoredZip(entries: [("arrow.cur", makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0))])
        try buildStoredZip(entries: [("inner.zip", innerZip)]).write(to: nestedZip)
        let nestedHash = sha256(nestedZip)
        assertThrowsReadableChineseError(try ZipPackImporter.inspect(zipURL: nestedZip), context: "nested-only zip")
        XCTAssertEqual(sha256(nestedZip), nestedHash)

        // 6. Install.inf path traversal & outside symlink rejected safely
        let badInfDir = root.appendingPathComponent("bad-inf-pack", isDirectory: true)
        try FileManager.default.createDirectory(at: badInfDir, withIntermediateDirectories: true)
        let outsideFile = root.appendingPathComponent("outside.cur")
        try makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0).write(to: outsideFile)
        let outsideFileHash = sha256(outsideFile)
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
        let maliciousInfURL = badInfDir.appendingPathComponent("Install.inf")
        try maliciousInf.data(using: .utf8)!.write(to: maliciousInfURL)
        let infHash = sha256(maliciousInfURL)
        let badInspection = try FolderPackImporter.inspect(folderURL: badInfDir)
        assertThrowsReadableChineseError(
            try FolderPackImporter.importScheme(badInspection.parseResult.schemes[0], from: badInspection),
            context: "INF traversal & symlink"
        )
        XCTAssertEqual(sha256(maliciousInfURL), infHash)
        XCTAssertEqual(sha256(outsideFile), outsideFileHash, "outside target file must not be modified")

        // 7. Oversized ZIP extraction limit (Zip Bomb guard) rejected
        let bombZip = root.appendingPathComponent("bomb.zip")
        try buildStoredZip(entries: [("big.cur", makeCUR(width: 64, height: 64, hotspotX: 0, hotspotY: 0))]).write(to: bombZip)
        let bombHash = sha256(bombZip)
        let tightLimits = ZipSecurityLimits(
            maxEntryCount: 200,
            maxTotalUncompressedBytes: 1024,
            maxCompressionRatio: 50
        )
        assertThrowsReadableChineseError(try ZipPackImporter.inspect(zipURL: bombZip, limits: tightLimits), context: "zip total size exceeded")
        XCTAssertEqual(sha256(bombZip), bombHash)

        assertNoLeakedZipTempDirectories(baseline: baselineZipTemps)
    }

    // MARK: - Cross-Format Negative Security Boundary Suite (All 9 Formats)

    func testCrossFormatNegativeSecurityBoundaryCorpusWithChineseErrorsAndZeroTempLeaks() throws {
        let baselineZipTemps = currentZipTempDirectories()
        let root = try makeSandboxDirectory(prefix: "aura-neg9-corpus")
        defer { try? FileManager.default.removeItem(at: root) }

        // 1. .cur: empty, oversized declared bitmap (>1024), corrupted DIB payload
        do {
            let emptyCur = root.appendingPathComponent("empty.cur")
            try Data().write(to: emptyCur)
            let emptyHash = sha256(emptyCur)
            assertThrowsReadableChineseError(try CurParser.parse(try Data(contentsOf: emptyCur)), context: "empty .cur")
            XCTAssertEqual(sha256(emptyCur), emptyHash)

            let corruptCur = root.appendingPathComponent("corrupt-dib.cur")
            var badCur = makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0)
            badCur.replaceSubrange(22..<badCur.count, with: Data(repeating: 0xAB, count: 16))
            try badCur.write(to: corruptCur)
            let corruptHash = sha256(corruptCur)
            assertThrowsReadableChineseError(try CurParser.parse(try Data(contentsOf: corruptCur)), context: "corrupt DIB .cur")
            XCTAssertEqual(sha256(corruptCur), corruptHash)

            // Oversized image dimension guard (>1024 px PNG-in-CUR)
            let oversizedDimCurURL = root.appendingPathComponent("oversized-dim.cur")
            let oversizedPng = try makePngData(width: 1025, height: 32, r: 40, g: 80, b: 120, a: 255)
            var oversizedDimCur = Data()
            appendUInt16(&oversizedDimCur, 0)
            appendUInt16(&oversizedDimCur, 2)
            appendUInt16(&oversizedDimCur, 1)
            oversizedDimCur.append(contentsOf: [0, 32, 0, 0])
            appendUInt16(&oversizedDimCur, 0)
            appendUInt16(&oversizedDimCur, 0)
            appendUInt32(&oversizedDimCur, UInt32(oversizedPng.count))
            appendUInt32(&oversizedDimCur, 22)
            oversizedDimCur.append(oversizedPng)
            try oversizedDimCur.write(to: oversizedDimCurURL)
            let oversizedDimHash = sha256(oversizedDimCurURL)
            assertThrowsReadableChineseError(try CurParser.parse(try Data(contentsOf: oversizedDimCurURL)), context: "oversized dimension .cur")
            XCTAssertEqual(sha256(oversizedDimCurURL), oversizedDimHash)

            // Oversized file guard (>10 MB, disk-backed SHA-256 verified)
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("oversized-10mb.cur"),
                payload: Data(count: CurParser.maxFileSize + 1),
                context: "oversized .cur"
            ) { try CurParser.parse($0) }
        }

        // 2. .ani: zero-frame anih, corrupted frame payload inside icon chunk, excessive frame count (>maxFrames), out-of-range seq
        do {
            // Corrupted frame inside valid RIFF/ACON container
            let corruptFrameAni = makeANIWithCustomFramePayloads(
                framePayloads: [makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0), Data("not-a-valid-cur-frame".utf8)]
            )
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("corrupt-frame.ani"),
                payload: corruptFrameAni,
                context: "corrupt frame .ani"
            ) { try AniParser.parse($0) }

            // Excessive frame count in anih
            let tooManyFramesAni = makeANIHeaderOnly(cFrames: UInt32(AniParser.maxFrames + 1), cSteps: UInt32(AniParser.maxFrames + 1))
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("too-many-frames.ani"),
                payload: tooManyFramesAni,
                context: "too many frames .ani"
            ) { try AniParser.parse($0) }

            // Zero-frame anih
            let zeroFrameAni = makeANIHeaderOnly(cFrames: 0, cSteps: 0)
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("zero-frame.ani"),
                payload: zeroFrameAni,
                context: "zero-frame .ani"
            ) { try AniParser.parse($0) }

            // Out-of-range playback sequence index
            let badSeqAni = makeANI(frameCount: 2, rates: [6, 6], seq: [0, 5])
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("bad-seq.ani"),
                payload: badSeqAni,
                context: "out-of-range seq .ani"
            ) { try AniParser.parse($0) }
        }

        // 3. Install.inf folder: missing Install.inf, symlink Install.inf, oversized Install.inf, corrupted referenced cursor
        do {
            let noInfDir = root.appendingPathComponent("no-inf-dir", isDirectory: true)
            try FileManager.default.createDirectory(at: noInfDir, withIntermediateDirectories: true)
            let loneCur = noInfDir.appendingPathComponent("arrow.cur")
            try makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0).write(to: loneCur)
            let loneHash = sha256(loneCur)
            assertThrowsReadableChineseError(try FolderPackImporter.inspect(folderURL: noInfDir), context: "missing Install.inf")
            XCTAssertEqual(sha256(loneCur), loneHash)

            let symInfDir = root.appendingPathComponent("symlink-inf-dir", isDirectory: true)
            try FileManager.default.createDirectory(at: symInfDir, withIntermediateDirectories: true)
            let externalInf = root.appendingPathComponent("external.inf")
            try Data("[Scheme.Reg]\nHKCU,\"Control Panel\\Cursors\\Schemes\",\"X\",,\"a.cur\"\n".utf8).write(to: externalInf)
            try FileManager.default.createSymbolicLink(
                at: symInfDir.appendingPathComponent("Install.inf"),
                withDestinationURL: externalInf
            )
            assertThrowsReadableChineseError(try FolderPackImporter.inspect(folderURL: symInfDir), context: "symlink Install.inf")

            let oversizedInfDir = root.appendingPathComponent("oversized-inf-dir", isDirectory: true)
            try FileManager.default.createDirectory(at: oversizedInfDir, withIntermediateDirectories: true)
            let hugeInfURL = oversizedInfDir.appendingPathComponent("Install.inf")
            try Data(repeating: 0x41, count: InfParser.maxFileSize + 1).write(to: hugeInfURL)
            let hugeInfHash = sha256(hugeInfURL)
            assertThrowsReadableChineseError(try FolderPackImporter.inspect(folderURL: oversizedInfDir), context: "oversized Install.inf")
            XCTAssertEqual(sha256(hugeInfURL), hugeInfHash)

            let corruptRefDir = root.appendingPathComponent("corrupt-ref-dir", isDirectory: true)
            try FileManager.default.createDirectory(at: corruptRefDir, withIntermediateDirectories: true)
            let brokenCurURL = corruptRefDir.appendingPathComponent("broken.cur")
            try Data("broken-cur-bytes".utf8).write(to: brokenCurURL)
            let brokenInfURL = corruptRefDir.appendingPathComponent("Install.inf")
            try Data("[Scheme.Reg]\nHKCU,\"Control Panel\\Cursors\\Schemes\",\"Broken\",,\"broken.cur\"\n".utf8).write(to: brokenInfURL)
            let brokenCurHash = sha256(brokenCurURL)
            let insp = try FolderPackImporter.inspect(folderURL: corruptRefDir)
            do {
                _ = try FolderPackImporter.importScheme(insp.parseResult.schemes[0], from: insp)
                XCTFail("Expected FolderPackError.noValidCursors for corrupt referenced cursor")
            } catch let error as FolderPackError {
                assertReadableChineseMessage(error.errorDescription ?? error.localizedDescription, context: "corrupt INF cursor")
                if case .noValidCursors(let skipped) = error {
                    XCTAssertFalse(skipped.isEmpty)
                    for item in skipped {
                        assertReadableChineseMessage(item.reason, context: "INF skipped item reason")
                    }
                } else {
                    XCTFail("Expected .noValidCursors, got \(error)")
                }
            }
            XCTAssertEqual(sha256(brokenCurURL), brokenCurHash)
        }

        // 4. .zip: corrupted archive, symlink entry, absolute path traversal, too many entries, real DEFLATE high-ratio Zip Bomb, corrupt payload inside ZIP
        do {
            let corruptZip = root.appendingPathComponent("corrupt.zip")
            try Data("PK\u{03}\u{04}not-a-valid-zip-structure".utf8).write(to: corruptZip)
            let corruptZipHash = sha256(corruptZip)
            assertThrowsReadableChineseError(try ZipPackImporter.inspect(zipURL: corruptZip), context: "corrupt zip")
            XCTAssertEqual(sha256(corruptZip), corruptZipHash)

            let symZip = root.appendingPathComponent("symlink-entry.zip")
            try buildZip(entries: [
                ZipEntrySpec(name: "evil-link.cur", data: Data("/etc/passwd".utf8), deflate: false, isSymlink: true)
            ]).write(to: symZip)
            let symZipHash = sha256(symZip)
            assertThrowsReadableChineseError(try ZipPackImporter.inspect(zipURL: symZip), context: "symlink zip")
            XCTAssertEqual(sha256(symZip), symZipHash)

            let outsideDir = root.appendingPathComponent("outside-write-guard", isDirectory: true)
            try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)
            let absTarget = outsideDir.appendingPathComponent("abs-evil.cur")

            let absZip = root.appendingPathComponent("abs-path.zip")
            try buildZip(entries: [
                ZipEntrySpec(name: absTarget.path, data: makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0), deflate: false)
            ]).write(to: absZip)
            let absZipHash = sha256(absZip)
            assertThrowsReadableChineseError(try ZipPackImporter.inspect(zipURL: absZip), context: "abs path zip")
            XCTAssertEqual(sha256(absZip), absZipHash)
            XCTAssertFalse(FileManager.default.fileExists(atPath: absTarget.path), "Absolute path ZIP entry must never write outside target dir")

            // Windows backslash traversal inside ZIP
            let winSlipZip = root.appendingPathComponent("win-slip.zip")
            try buildStoredZip(entries: [("..\\..\\win-escaped.cur", makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0))]).write(to: winSlipZip)
            let winSlipHash = sha256(winSlipZip)
            assertThrowsReadableChineseError(try ZipPackImporter.inspect(zipURL: winSlipZip), context: "windows backslash zip slip")
            XCTAssertEqual(sha256(winSlipZip), winSlipHash)
            XCTAssertFalse(FileManager.default.fileExists(atPath: root.deletingLastPathComponent().appendingPathComponent("win-escaped.cur").path))

            // Real DEFLATE Zip Bomb (2 MB of zeros compresses to ~2 KB -> ratio ~1000x > 100x)
            let ratioBombZip = root.appendingPathComponent("ratio-bomb.zip")
            let twoMBZeros = Data(repeating: 0x00, count: 2 * 1024 * 1024)
            try buildZip(entries: [
                ZipEntrySpec(name: "bomb.cur", data: twoMBZeros, deflate: true)
            ]).write(to: ratioBombZip)
            let ratioBombHash = sha256(ratioBombZip)
            do {
                _ = try ZipPackImporter.inspect(zipURL: ratioBombZip)
                XCTFail("Expected suspiciousCompressionRatio error for DEFLATE Zip Bomb")
            } catch let error as ZipPackError {
                XCTAssertEqual(error, .suspiciousCompressionRatio)
                assertReadableChineseMessage(error.errorDescription ?? error.localizedDescription, context: "zip bomb ratio")
            }
            XCTAssertEqual(sha256(ratioBombZip), ratioBombHash)

            // Entry count limit exceeded
            let manyZip = root.appendingPathComponent("too-many.zip")
            let tinyCur = makeCUR(width: 16, height: 16, hotspotX: 0, hotspotY: 0)
            try buildStoredZip(entries: [
                ("a.cur", tinyCur), ("b.cur", tinyCur), ("c.cur", tinyCur)
            ]).write(to: manyZip)
            let manyHash = sha256(manyZip)
            assertThrowsReadableChineseError(
                try ZipPackImporter.inspect(zipURL: manyZip, limits: ZipSecurityLimits(maxEntryCount: 2)),
                context: "zip too many entries"
            )
            XCTAssertEqual(sha256(manyZip), manyHash)

            // ZIP containing only corrupt cursor files -> noValidCursors + temp cleanup
            let corruptInnerZip = root.appendingPathComponent("corrupt-inner.zip")
            try buildStoredZip(entries: [("bad.cur", Data("junk".utf8)), ("bad.svg", Data("<svg><script>x</script></svg>".utf8))]).write(to: corruptInnerZip)
            let corruptInnerHash = sha256(corruptInnerZip)
            let insp = try ZipPackImporter.inspect(zipURL: corruptInnerZip)
            let tempDir = insp.temporaryDirectoryURL
            defer { insp.cleanup() }
            assertThrowsReadableChineseError(try ZipPackImporter.importContents(from: insp), context: "zip with only corrupt cursors")
            insp.cleanup()
            XCTAssertFalse(FileManager.default.fileExists(atPath: tempDir.path))
            XCTAssertEqual(sha256(corruptInnerZip), corruptInnerHash)
        }

        // 5. .cape: empty, invalid plist, >64 cursors, non-divisible animated sheet, corrupt PNG rep, NaN/zero frames + mixed partial skip
        do {
            let emptyCape = root.appendingPathComponent("empty.cape")
            try Data().write(to: emptyCape)
            let emptyCapeHash = sha256(emptyCape)
            assertThrowsReadableChineseError(try CapeParser.parse(try Data(contentsOf: emptyCape)), context: "empty .cape")
            XCTAssertEqual(sha256(emptyCape), emptyCapeHash)

            let badPlistCape = root.appendingPathComponent("invalid.cape")
            try Data("<plist><broken".utf8).write(to: badPlistCape)
            let badPlistHash = sha256(badPlistCape)
            assertThrowsReadableChineseError(try CapeParser.parse(try Data(contentsOf: badPlistCape)), context: "invalid plist .cape")
            XCTAssertEqual(sha256(badPlistCape), badPlistHash)

            // Too many cursors (> 64)
            var overDict: [String: Any] = [:]
            for idx in 0...CapeParser.maxCursorEntries {
                overDict["com.example.cursor.\(idx)"] = ["Representations": [Data()]]
            }
            let overCapeData = try PropertyListSerialization.data(
                fromPropertyList: ["CapeName": "TooMany", "Cursors": overDict],
                format: .xml,
                options: 0
            )
            let overCapeURL = root.appendingPathComponent("too-many.cape")
            try overCapeData.write(to: overCapeURL)
            let overCapeHash = sha256(overCapeURL)
            assertThrowsReadableChineseError(try CapeParser.parse(try Data(contentsOf: overCapeURL)), context: "too many cursors .cape")
            XCTAssertEqual(sha256(overCapeURL), overCapeHash)

            // Mixed .cape: 1 valid cursor + 3 malformed/corrupt/non-divisible/invalid-frame entries -> skips carry readable Chinese reasons
            let validPng = try XCTUnwrap(CapeParser.pngData(from: makeSolidImage(width: 32, height: 32, r: 10, g: 20, b: 30, a: 255)))
            let oddSheetPng = try XCTUnwrap(CapeParser.pngData(from: makeSolidImage(width: 32, height: 65, r: 10, g: 20, b: 30, a: 255)))
            let mixedCapeDict: [String: Any] = [
                "CapeName": "MixedValidationCape",
                "Cursors": [
                    "com.apple.coregraphics.Arrow": [
                        "FrameCount": 1, "FrameDuration": 0.0,
                        "HotSpotX": 2.0, "HotSpotY": 2.0,
                        "PointsWide": 32.0, "PointsHigh": 32.0,
                        "Representations": [validPng]
                    ],
                    "com.apple.coregraphics.Wait": [
                        "FrameCount": 2, "FrameDuration": 0.1,
                        "HotSpotX": 16.0, "HotSpotY": 16.0,
                        "PointsWide": 32.0, "PointsHigh": 32.0,
                        "Representations": [oddSheetPng]
                    ],
                    "com.apple.coregraphics.IBeam": [
                        "FrameCount": 1, "FrameDuration": 0.0,
                        "HotSpotX": 4.0, "HotSpotY": 4.0,
                        "PointsWide": 32.0, "PointsHigh": 32.0,
                        "Representations": [Data("corrupted-png-bytes".utf8)]
                    ],
                    "com.apple.cursor.13": [
                        "FrameCount": 0, "FrameDuration": 0.1,
                        "HotSpotX": 0.0, "HotSpotY": 0.0,
                        "PointsWide": 32.0, "PointsHigh": 32.0,
                        "Representations": [validPng]
                    ],
                    "com.apple.cursor.20": [
                        "FrameCount": 1, "FrameDuration": 0.0,
                        "HotSpotX": 0.0, "HotSpotY": 0.0,
                        "PointsWide": -32.0, "PointsHigh": 32.0,
                        "Representations": [validPng]
                    ]
                ]
            ]
            let mixedCapeData = try PropertyListSerialization.data(fromPropertyList: mixedCapeDict, format: .xml, options: 0)
            let mixedCapeURL = root.appendingPathComponent("mixed.cape")
            try mixedCapeData.write(to: mixedCapeURL)
            let mixedCapeHash = sha256(mixedCapeURL)
            let mixedOutcome = try CapeParser.parse(try Data(contentsOf: mixedCapeURL))
            XCTAssertEqual(mixedOutcome.cursors.count, 1)
            XCTAssertEqual(mixedOutcome.skipped.count, 4)
            for item in mixedOutcome.skipped {
                assertReadableChineseMessage(item.reason, context: "cape skipped entry \(item.key)")
            }
            XCTAssertEqual(sha256(mixedCapeURL), mixedCapeHash)
        }

        // 6. Xcursor: empty, bad magic, truncated pixels, overlapping TOC, oversized dimensions, excessive TOC, symlink escape & cyclic symlinks
        do {
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("empty.xcur"),
                payload: Data(),
                context: "empty xcursor"
            ) { try XcursorParser.parseAndConvert($0, sourceName: "empty", role: .arrow) }
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("bad-magic.xcur"),
                payload: Data("NOTXCUR".utf8),
                context: "bad magic xcursor"
            ) { try XcursorParser.parseAndConvert($0, sourceName: "bad", role: .arrow) }

            // Truncated pixel buffer
            var truncXcur = makeSyntheticXcursor(chunks: [
                (nominal: 32, width: 32, height: 32, hotX: 0, hotY: 0, delayMs: 0, r: 255, g: 255, b: 255, a: 255)
            ])
            truncXcur.removeLast(128)
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("trunc.xcur"),
                payload: truncXcur,
                context: "truncated xcursor pixels"
            ) { try XcursorParser.parseAndConvert($0, sourceName: "trunc", role: .arrow) }

            // Oversized image chunk (> 1024px)
            let hugeHeaderXcur = makeXcursorWithDeclaredDimensions(width: 2048, height: 32)
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("oversized.xcur"),
                payload: hugeHeaderXcur,
                context: "oversized xcursor"
            ) { try XcursorParser.parseAndConvert($0, sourceName: "huge", role: .arrow) }

            // Overlapping TOC byte ranges
            let overlapXcur = makeOverlappingTocXcursor()
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("overlap.xcur"),
                payload: overlapXcur,
                context: "overlapping TOC xcursor"
            ) { try XcursorParser.parseAndConvert($0, sourceName: "overlap", role: .arrow) }

            // Excessive TOC count (> 2048)
            var tooManyToc = Data("Xcur".utf8)
            appendUInt32(&tooManyToc, 16)
            appendUInt32(&tooManyToc, 0x00010000)
            appendUInt32(&tooManyToc, UInt32(XcursorParser.maxTocEntries + 1))
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("many-toc.xcur"),
                payload: tooManyToc,
                context: "too many TOC xcursor"
            ) { try XcursorParser.parseAndConvert($0, sourceName: "manytoc", role: .arrow) }

            // Xcursor theme with prefix-similar directory escape, cyclic symlink, and corrupt Xcursor binary
            let themeDir = root.appendingPathComponent("xcur-neg-theme", isDirectory: true)
            let evilSibling = root.appendingPathComponent("xcur-neg-theme-evil", isDirectory: true)
            let cursorsDir = themeDir.appendingPathComponent("cursors", isDirectory: true)
            try FileManager.default.createDirectory(at: cursorsDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: evilSibling, withIntermediateDirectories: true)

            let validArrow = makeSyntheticXcursor(chunks: [
                (nominal: 32, width: 32, height: 32, hotX: 2, hotY: 2, delayMs: 0, r: 255, g: 255, b: 255, a: 255)
            ])
            let validArrowURL = cursorsDir.appendingPathComponent("left_ptr")
            try validArrow.write(to: validArrowURL)
            let corruptWatchURL = cursorsDir.appendingPathComponent("watch")
            try truncXcur.write(to: corruptWatchURL)

            let evilSecretURL = evilSibling.appendingPathComponent("secret")
            try validArrow.write(to: evilSecretURL)
            let evilSecretHash = sha256(evilSecretURL)
            try FileManager.default.createSymbolicLink(
                atPath: cursorsDir.appendingPathComponent("hand2").path,
                withDestinationPath: evilSecretURL.path
            )
            try FileManager.default.createSymbolicLink(
                atPath: cursorsDir.appendingPathComponent("loop_a").path,
                withDestinationPath: "loop_b"
            )
            try FileManager.default.createSymbolicLink(
                atPath: cursorsDir.appendingPathComponent("loop_b").path,
                withDestinationPath: "loop_a"
            )

            let validArrowHash = sha256(validArrowURL)
            let corruptWatchHash = sha256(corruptWatchURL)
            let themeOutcome = try XcursorThemeImporter.importTheme(from: themeDir)
            XCTAssertEqual(themeOutcome.cursors.count, 1)
            XCTAssertGreaterThanOrEqual(themeOutcome.skipped.count, 3)
            for item in themeOutcome.skipped {
                assertReadableChineseMessage(item.reason, context: "xcursor theme skipped \(item.name)")
            }
            XCTAssertEqual(sha256(validArrowURL), validArrowHash)
            XCTAssertEqual(sha256(corruptWatchURL), corruptWatchHash)
            XCTAssertEqual(sha256(evilSecretURL), evilSecretHash, "External Xcursor decoy file must not be modified")
        }

        // 7 & 8. PNG & GIF negative: empty, fake, truncated PNG/GIF, oversized >1024px, GIF >200 frames
        do {
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("empty.png"),
                payload: Data(),
                context: "empty media"
            ) { try MediaCursorConverter.convert($0, baseName: "empty") }
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("fake.png"),
                payload: Data("fake-png".utf8),
                context: "fake png"
            ) { try MediaCursorConverter.convert($0, baseName: "fake") }

            // Truncated PNG (signature + partial IHDR)
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("trunc.png"),
                payload: Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D]),
                context: "truncated png"
            ) { try MediaCursorConverter.convert($0, baseName: "trunc") }

            // Truncated GIF
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("trunc.gif"),
                payload: Data("GIF89a\u{10}\u{00}\u{10}\u{00}".utf8),
                context: "truncated gif"
            ) { try MediaCursorConverter.convert($0, baseName: "truncgif") }

            // Oversized PNG (1025x32)
            try verifyNegativeFileImmutable(
                at: root.appendingPathComponent("huge.png"),
                payload: try makePngData(width: 1025, height: 32, r: 10, g: 20, b: 30, a: 255),
                context: "oversized png"
            ) { try MediaCursorConverter.convert($0, baseName: "huge") }

            // Oversized GIF frame count (201 > 200)
            let tooManyGifURL = root.appendingPathComponent("too-many-frames.gif")
            let delays201 = Array(repeating: 0.05, count: MediaCursorConverter.maxGifFrames + 1)
            try makeGifData(width: 2, height: 2, delays: delays201).write(to: tooManyGifURL)
            let tooManyGifHash = sha256(tooManyGifURL)
            do {
                _ = try MediaCursorConverter.convert(try Data(contentsOf: tooManyGifURL), baseName: "manygif")
                XCTFail("Expected tooManyFrames error for 201-frame GIF")
            } catch let error as MediaConvertError {
                XCTAssertEqual(error, .tooManyFrames(MediaCursorConverter.maxGifFrames + 1))
                assertReadableChineseMessage(error.errorDescription ?? error.localizedDescription, context: "too many gif frames")
            }
            XCTAssertEqual(sha256(tooManyGifURL), tooManyGifHash)
        }

        // 9. SVG negative: malformed XML, empty/defs-only, XXE, <script>, <foreignObject>, external href, onload, deep nesting, too many elements, oversized >2MB
        do {
            let svgNegatives: [(String, Data)] = [
                ("malformed.svg", Data("<svg viewBox=\"0 0 32 32\"><path d=\"M0 0\"".utf8)),
                ("empty-defs.svg", Data("<svg viewBox=\"0 0 32 32\"><defs><rect width=\"32\" height=\"32\"/></defs></svg>".utf8)),
                ("xxe.svg", Data("<!DOCTYPE svg [<!ENTITY xxe SYSTEM \"file:///etc/passwd\">]><svg viewBox=\"0 0 32 32\"><rect width=\"32\" height=\"32\"/></svg>".utf8)),
                ("script.svg", Data("<svg viewBox=\"0 0 32 32\"><script>alert(1)</script><rect width=\"32\" height=\"32\"/></svg>".utf8)),
                ("foreign.svg", Data("<svg viewBox=\"0 0 32 32\"><foreignObject width=\"32\" height=\"32\"/></svg>".utf8)),
                ("ext-href.svg", Data("<svg viewBox=\"0 0 32 32\"><image href=\"https://evil.example/x.png\" width=\"32\" height=\"32\"/></svg>".utf8)),
                ("js-href.svg", Data("<svg viewBox=\"0 0 32 32\"><a href=\"javascript:alert(1)\"><rect width=\"32\" height=\"32\"/></a></svg>".utf8)),
                ("event-attr.svg", Data("<svg viewBox=\"0 0 32 32\" onload=\"alert(1)\"><rect width=\"32\" height=\"32\"/></svg>".utf8)),
                ("deep-nest.svg", Data(makeDeeplyNestedSVG(depth: SvgParser.maxNestingDepth + 2).utf8)),
                ("too-many-elems.svg", Data(makeManyElementsSVG(count: SvgParser.maxElementCount + 5).utf8)),
                ("oversized.svg", Data("<svg viewBox=\"0 0 32 32\">".utf8) + Data(repeating: 0x20, count: SvgParser.maxFileSize + 16) + Data("</svg>".utf8))
            ]

            for (name, payload) in svgNegatives {
                let svgURL = root.appendingPathComponent(name)
                try payload.write(to: svgURL)
                let beforeHash = sha256(svgURL)
                assertThrowsReadableChineseError(try SvgParser.parse(try Data(contentsOf: svgURL)), context: "negative SVG \(name)")
                XCTAssertEqual(sha256(svgURL), beforeHash, "negative SVG \(name) must not be modified")
            }
        }

        assertNoLeakedZipTempDirectories(baseline: baselineZipTemps)
    }

    // MARK: - Verification Helpers

    private func makeSandboxDirectory(prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func currentZipTempDirectories() -> Set<String> {
        let tmp = FileManager.default.temporaryDirectory
        let items = (try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)) ?? []
        return Set(
            items
                .map(\.lastPathComponent)
                .filter { $0.hasPrefix(ZipPackImporter.tempDirectoryPrefix) }
        )
    }

    private func assertNoLeakedZipTempDirectories(
        baseline: Set<String>,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let after = currentZipTempDirectories()
        let leaked = after.subtracting(baseline)
        XCTAssertTrue(
            leaked.isEmpty,
            "Leaked temporary ZIP directories detected: \(leaked.sorted().joined(separator: ", "))",
            file: file,
            line: line
        )
    }

    private func assertThrowsReadableChineseError<T>(
        _ expression: @autoclosure () throws -> T,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            _ = try expression()
            XCTFail("Expected error to be thrown for \(context)", file: file, line: line)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            assertReadableChineseMessage(message, context: context, file: file, line: line)
        }
    }

    private func verifyNegativeFileImmutable<T>(
        at url: URL,
        payload: Data,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        operation: (Data) throws -> T
    ) throws {
        try payload.write(to: url)
        let beforeHash = sha256(url)
        assertThrowsReadableChineseError(try operation(try Data(contentsOf: url)), context: context, file: file, line: line)
        XCTAssertEqual(sha256(url), beforeHash, "Source file for \(context) must remain unchanged", file: file, line: line)
    }

    private func assertReadableChineseMessage(
        _ message: String,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertFalse(trimmed.isEmpty, "Error message for \(context) must not be empty", file: file, line: line)
        var maxConsecutiveChinese = 0
        var currentRun = 0
        for scalar in trimmed.unicodeScalars {
            if (0x4E00...0x9FFF).contains(scalar.value) {
                currentRun += 1
                if currentRun > maxConsecutiveChinese { maxConsecutiveChinese = currentRun }
            } else {
                currentRun = 0
            }
        }
        XCTAssertGreaterThanOrEqual(
            maxConsecutiveChinese,
            2,
            "Error message for \(context) must contain readable Chinese phrasing, got: \(trimmed)",
            file: file,
            line: line
        )
        let forbiddenFallbacks = [
            "The operation couldn’t be completed",
            "The operation couldn't be completed",
            "未能完成该操作",
            "NSCocoaErrorDomain",
            "NSPOSIXErrorDomain",
            "NSOSStatusErrorDomain",
            "CFErrorDomain",
            "Error Domain=",
            "Swift."
        ]
        for forbidden in forbiddenFallbacks {
            XCTAssertFalse(
                trimmed.contains(forbidden),
                "Error message for \(context) must not expose raw system fallback '\(forbidden)': \(trimmed)",
                file: file,
                line: line
            )
        }
    }

    private func sha256(_ url: URL) -> String {
        let data = (try? Data(contentsOf: url)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Minimal Binary & Media Builders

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

    private func makeANIWithCustomFramePayloads(framePayloads: [Data]) -> Data {
        var anih = Data()
        appendUInt32(&anih, 36)
        appendUInt32(&anih, UInt32(framePayloads.count))
        appendUInt32(&anih, UInt32(framePayloads.count))
        appendUInt32(&anih, 16)
        appendUInt32(&anih, 16)
        appendUInt32(&anih, 32)
        appendUInt32(&anih, 1)
        appendUInt32(&anih, 6)
        appendUInt32(&anih, 1)

        var body = Data("ACON".utf8)
        appendChunk(&body, tag: "anih", payload: anih)

        var framPayload = Data("fram".utf8)
        for payload in framePayloads {
            appendChunk(&framPayload, tag: "icon", payload: payload)
        }
        appendChunk(&body, tag: "LIST", payload: framPayload)

        var riff = Data("RIFF".utf8)
        appendUInt32(&riff, UInt32(body.count))
        riff.append(body)
        return riff
    }

    private func makeANIHeaderOnly(cFrames: UInt32, cSteps: UInt32) -> Data {
        var anih = Data()
        appendUInt32(&anih, 36)
        appendUInt32(&anih, cFrames)
        appendUInt32(&anih, cSteps)
        appendUInt32(&anih, 32)
        appendUInt32(&anih, 32)
        appendUInt32(&anih, 32)
        appendUInt32(&anih, 1)
        appendUInt32(&anih, 6)
        appendUInt32(&anih, 1)

        var body = Data("ACON".utf8)
        appendChunk(&body, tag: "anih", payload: anih)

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

    private struct ZipEntrySpec {
        let name: String
        let data: Data
        let deflate: Bool
        let isSymlink: Bool
        let generalFlag: UInt16

        init(name: String, data: Data, deflate: Bool = false, isSymlink: Bool = false, generalFlag: UInt16 = 0x0800) {
            self.name = name
            self.data = data
            self.deflate = deflate
            self.isSymlink = isSymlink
            self.generalFlag = generalFlag
        }
    }

    private func buildStoredZip(entries: [(String, Data)], generalFlag: UInt16 = 0x0800) -> Data {
        let specs = entries.map { ZipEntrySpec(name: $0.0, data: $0.1, deflate: false, isSymlink: false, generalFlag: generalFlag) }
        return (try? buildZip(entries: specs)) ?? Data()
    }

    private func buildZip(entries: [ZipEntrySpec]) throws -> Data {
        var archive = Data()
        var centralDir = Data()
        for entry in entries {
            let nameData = Data(entry.name.utf8)
            let localOffset = UInt32(archive.count)
            let crc = crc32(entry.data)
            let method: UInt16 = entry.deflate ? 8 : 0
            let payload: Data = entry.deflate ? try deflateRaw(entry.data) : entry.data
            let versionMadeBy: UInt16 = (3 << 8) | 20 // UNIX
            let unixMode: UInt32 = entry.isSymlink ? 0o120777 : 0o100644
            let externalAttr: UInt32 = unixMode << 16

            // Local file header
            appendUInt32(&archive, 0x04034B50)
            appendUInt16(&archive, 20)
            appendUInt16(&archive, entry.generalFlag)
            appendUInt16(&archive, method)
            appendUInt16(&archive, 0)
            appendUInt16(&archive, 0)
            appendUInt32(&archive, crc)
            appendUInt32(&archive, UInt32(payload.count))
            appendUInt32(&archive, UInt32(entry.data.count))
            appendUInt16(&archive, UInt16(nameData.count))
            appendUInt16(&archive, 0)
            archive.append(nameData)
            archive.append(payload)

            // Central directory header
            appendUInt32(&centralDir, 0x02014B50)
            appendUInt16(&centralDir, versionMadeBy)
            appendUInt16(&centralDir, 20)
            appendUInt16(&centralDir, entry.generalFlag)
            appendUInt16(&centralDir, method)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt32(&centralDir, crc)
            appendUInt32(&centralDir, UInt32(payload.count))
            appendUInt32(&centralDir, UInt32(entry.data.count))
            appendUInt16(&centralDir, UInt16(nameData.count))
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt32(&centralDir, externalAttr)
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

    private func makeSolidImage(width: Int, height: Int, r: UInt8, g: UInt8, b: UInt8, a: UInt8) -> CGImage {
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
        ctx.setFillColor(
            red: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: CGFloat(a) / 255.0
        )
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    private func makeVerticalSpriteSheet(
        frameWidth: Int,
        frameHeight: Int,
        frameColors: [(UInt8, UInt8, UInt8, UInt8)]
    ) -> CGImage {
        let totalHeight = frameHeight * frameColors.count
        let ctx = CGContext(
            data: nil,
            width: frameWidth,
            height: totalHeight,
            bitsPerComponent: 8,
            bytesPerRow: frameWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        // CGImage.cropping uses top-left origin while CGContext uses bottom-left origin
        for (idx, color) in frameColors.enumerated() {
            let yBottom = totalHeight - (idx + 1) * frameHeight
            ctx.setFillColor(
                red: CGFloat(color.0) / 255.0,
                green: CGFloat(color.1) / 255.0,
                blue: CGFloat(color.2) / 255.0,
                alpha: CGFloat(color.3) / 255.0
            )
            ctx.fill(CGRect(x: 0, y: yBottom, width: frameWidth, height: frameHeight))
        }
        return ctx.makeImage()!
    }

    private func stitchVerticalSpriteSheet(frames: [CGImage]) -> CGImage {
        let w = frames[0].width
        let h = frames[0].height
        let totalHeight = h * frames.count
        let ctx = CGContext(
            data: nil,
            width: w,
            height: totalHeight,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        for (idx, frame) in frames.enumerated() {
            let yBottom = totalHeight - (idx + 1) * h
            ctx.draw(frame, in: CGRect(x: 0, y: yBottom, width: w, height: h))
        }
        return ctx.makeImage()!
    }

    private func samplePixelRGBA(_ image: CGImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let ctx = CGContext(
            data: &bytes,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let offset = (y * image.width + x) * 4
        return (Int(bytes[offset]), Int(bytes[offset + 1]), Int(bytes[offset + 2]), Int(bytes[offset + 3]))
    }

    private func makePngData(width: Int, height: Int, r: UInt8, g: UInt8, b: UInt8, a: UInt8) throws -> Data {
        let img = makeSolidImage(width: width, height: height, r: r, g: g, b: b, a: a)
        let mutable = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(mutable, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, img, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return mutable as Data
    }

    private func makeGifData(width: Int, height: Int, delays: [Double]) throws -> Data {
        let mutable = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(mutable, UTType.gif.identifier as CFString, delays.count, nil))
        let fileProps: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
        CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
        for (idx, delay) in delays.enumerated() {
            let frameProps: [CFString: Any] = [
                kCGImagePropertyGIFDictionary: [
                    kCGImagePropertyGIFUnclampedDelayTime: delay,
                    kCGImagePropertyGIFDelayTime: delay
                ]
            ]
            let shade = UInt8((idx * 53 + 40) % 255)
            let img = makeSolidImage(width: width, height: height, r: shade, g: 140, b: 220, a: 255)
            CGImageDestinationAddImage(dest, img, frameProps as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return mutable as Data
    }

    private func makeSyntheticXcursor(
        chunks: [(nominal: Int, width: Int, height: Int, hotX: Int, hotY: Int, delayMs: UInt32, r: UInt8, g: UInt8, b: UInt8, a: UInt8)]
    ) -> Data {
        var data = Data("Xcur".utf8)
        appendUInt32(&data, 16)
        appendUInt32(&data, 0x00010000)
        appendUInt32(&data, UInt32(chunks.count))

        var chunkBlobs: [Data] = []
        for c in chunks {
            var blob = Data()
            appendUInt32(&blob, 36)
            appendUInt32(&blob, XcursorParser.imageChunkType)
            appendUInt32(&blob, UInt32(c.nominal))
            appendUInt32(&blob, 1)
            appendUInt32(&blob, UInt32(c.width))
            appendUInt32(&blob, UInt32(c.height))
            appendUInt32(&blob, UInt32(c.hotX))
            appendUInt32(&blob, UInt32(c.hotY))
            appendUInt32(&blob, c.delayMs)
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
            appendUInt32(&data, XcursorParser.imageChunkType)
            appendUInt32(&data, UInt32(c.nominal))
            appendUInt32(&data, offset)
            offset += UInt32(chunkBlobs[idx].count)
        }
        for blob in chunkBlobs {
            data.append(blob)
        }
        return data
    }

    private func makeXcursorWithDeclaredDimensions(width: UInt32, height: UInt32) -> Data {
        var data = Data("Xcur".utf8)
        appendUInt32(&data, 16)
        appendUInt32(&data, 0x00010000)
        appendUInt32(&data, 1)
        appendUInt32(&data, XcursorParser.imageChunkType)
        appendUInt32(&data, 32)
        appendUInt32(&data, 28)
        appendUInt32(&data, 36)
        appendUInt32(&data, XcursorParser.imageChunkType)
        appendUInt32(&data, 32)
        appendUInt32(&data, 1)
        appendUInt32(&data, width)
        appendUInt32(&data, height)
        appendUInt32(&data, 0)
        appendUInt32(&data, 0)
        appendUInt32(&data, 0)
        return data
    }

    private func makeOverlappingTocXcursor() -> Data {
        var data = Data("Xcur".utf8)
        appendUInt32(&data, 16)
        appendUInt32(&data, 0x00010000)
        appendUInt32(&data, 2)
        appendUInt32(&data, XcursorParser.imageChunkType)
        appendUInt32(&data, 16)
        appendUInt32(&data, 40)
        appendUInt32(&data, XcursorParser.imageChunkType)
        appendUInt32(&data, 16)
        appendUInt32(&data, 76)

        appendUInt32(&data, 36)
        appendUInt32(&data, XcursorParser.imageChunkType)
        appendUInt32(&data, 16)
        appendUInt32(&data, 1)
        appendUInt32(&data, 16)
        appendUInt32(&data, 16)
        appendUInt32(&data, 0)
        appendUInt32(&data, 0)
        appendUInt32(&data, 0)

        appendUInt32(&data, 36)
        appendUInt32(&data, XcursorParser.imageChunkType)
        appendUInt32(&data, 16)
        appendUInt32(&data, 1)
        appendUInt32(&data, 2)
        appendUInt32(&data, 2)
        appendUInt32(&data, 0)
        appendUInt32(&data, 0)
        appendUInt32(&data, 0)

        data.append(Data(repeating: 0xFF, count: 16 * 16 * 4))
        return data
    }

    private func makeSampleArrowSVG(hotspotX: Int, hotspotY: Int) -> String {
        """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" data-hotspot-x="\(hotspotX)" data-hotspot-y="\(hotspotY)">
          <defs>
            <linearGradient id="g1" x1="0%" y1="0%" x2="100%" y2="100%">
              <stop offset="0%" stop-color="#2f7cf6" />
              <stop offset="100%" stop-color="#8b5cf6" />
            </linearGradient>
          </defs>
          <g transform="translate(2, 2)">
            <path d="M 4 2 L 4 48 L 16 36 L 26 54 L 32 50 L 22 32 L 40 32 Z" fill="url(#g1)" stroke="#ffffff" stroke-width="2" />
          </g>
        </svg>
        """
    }

    private func makeSampleLargeIconSVG() -> String {
        """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
          <defs>
            <radialGradient id="rg" cx="50%" cy="50%" r="50%">
              <stop offset="0%" stop-color="#38bdf8" />
              <stop offset="100%" stop-color="#1d4ed8" />
            </radialGradient>
          </defs>
          <rect x="48" y="48" width="416" height="416" rx="64" fill="url(#rg)" />
          <path d="M128 256a128 128 0 01256 0 128 128 0 11-256 0Z" fill="#ffffff" opacity="0.85" />
        </svg>
        """
    }

    private func makeDeeplyNestedSVG(depth: Int) -> String {
        let open = String(repeating: "<g>", count: depth)
        let close = String(repeating: "</g>", count: depth)
        return "<svg viewBox=\"0 0 32 32\">\(open)<rect width=\"16\" height=\"16\"/>\(close)</svg>"
    }

    private func makeManyElementsSVG(count: Int) -> String {
        let rects = String(repeating: "<rect width=\"1\" height=\"1\"/>", count: count)
        return "<svg viewBox=\"0 0 32 32\">\(rects)</svg>"
    }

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
