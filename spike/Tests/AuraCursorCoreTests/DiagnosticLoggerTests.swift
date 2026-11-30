import Foundation
import XCTest
@testable import AuraCursorCore

final class DiagnosticLoggerTests: XCTestCase {
    func testSanitizerStripsAbsolutePathsFileURLsAndPercentEncodedVolumes() {
        let raw = "无法读取 file:///Volumes/%E6%95%B0%E6%8D%AE/Users/alice/Downloads/pack.zip、无法打开“/Volumes/Alice Disk/My Cursors/pack.zip”、“/Users/alice smith/Desktop/a.cur” 与 /Users/alice/Desktop/arrow.cur 及 /private/var/folders/ab/cd/T/aura-tmp/file.ani 和 ~/Documents/test.cur"
        let cleaned = DiagnosticSanitizer.sanitize(raw)

        XCTAssertFalse(cleaned.contains("alice"))
        XCTAssertFalse(cleaned.contains("Alice"))
        XCTAssertFalse(cleaned.contains("Disk"))
        XCTAssertFalse(cleaned.contains("smith"))
        XCTAssertFalse(cleaned.contains("/Users/"))
        XCTAssertFalse(cleaned.contains("/Volumes/"))
        XCTAssertFalse(cleaned.contains("/var/folders/"))
        XCTAssertFalse(cleaned.contains("file://"))
        XCTAssertFalse(cleaned.contains("~/Documents"))
        XCTAssertTrue(cleaned.contains("<redacted-url>"))
        XCTAssertTrue(cleaned.contains("<redacted-path>"))
        XCTAssertTrue(cleaned.contains("<redacted-temp>"))
    }

    func testLoggerWritesValidJSONLAndRotatesWhenExceedingMaxBytes() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-diag-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let logger = DiagnosticLogger(logsDirectory: tempDir, maxFileBytes: 1200)
        for index in 0..<25 {
            logger.log(
                kind: .importResult,
                sourceKind: "zip",
                role: "arrow",
                status: "ok",
                count: index,
                detail: "imported from /Users/secretuser/Downloads/pack-\(index).zip",
                metadata: ["source": "/Volumes/PrivateDisk/pack-\(index).zip"]
            )
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: logger.currentLogURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: logger.archiveLogURL.path))

        let events = logger.recentEvents(limit: 100)
        XCTAssertFalse(events.isEmpty)
        for event in events {
            XCTAssertFalse(event.detail?.contains("secretuser") ?? false)
            XCTAssertFalse(event.metadata?["source"]?.contains("PrivateDisk") ?? false)
        }
    }

    func testDiagnosticBundleEncodingSanitizesAllFields() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-bundle-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let logger = DiagnosticLogger(logsDirectory: tempDir)
        logger.log(kind: .cursorApply, role: "arrow", status: "ok", detail: "applied /Users/bob/cursor.cur")

        let bundle = DiagnosticBundle(
            appVersion: "0.1",
            buildNumber: "1",
            system: .init(osVersion: "Version 15.8.1", architecture: "arm64", displaySummary: "1 台显示器（2x）"),
            engine: .init(
                healthStatus: "引擎正常",
                healthNotice: nil,
                roleCapabilities: [
                    .init(role: "arrow", key: "com.apple.coregraphics.Arrow", isReadable: true),
                    .init(role: "ibeam", key: "com.apple.coregraphics.IBeam", isReadable: true),
                    .init(role: "hand", key: "com.apple.cursor.13", isReadable: true)
                ]
            ),
            session: .init(appliedRoles: ["arrow"], wantsLaunchAtLogin: true, loginItemStatus: "已启用", libraryEntryCount: 3),
            recentEvents: logger.recentEvents(limit: 50)
        )

        let data = try logger.encodeBundle(bundle)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("/Users/bob"))

        let decoded = try JSONDecoder().decode(DiagnosticBundle.self, from: data)
        XCTAssertEqual(decoded.schemaVersion, "1")
        XCTAssertEqual(decoded.engine.roleCapabilities.count, 3)
        XCTAssertEqual(decoded.recentEvents.count, 1)
    }
}
