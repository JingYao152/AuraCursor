import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import AuraCursorCore

final class LocalizationTests: XCTestCase {
    // MARK: - Language Assertion Helpers

    private func containsHanCharacter(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
                || (0x3400...0x4DBF).contains(scalar.value)
        }
    }

    private func containsCJKOrChinesePunctuation(_ text: String) -> Bool {
        let extraChinesePunctuation: Set<Unicode.Scalar> = [
            "\u{201C}", "\u{201D}", "\u{2018}", "\u{2019}"
        ]
        return text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
                || (0x3400...0x4DBF).contains(scalar.value)
                || (0x3000...0x303F).contains(scalar.value)
                || (0xFF00...0xFFEF).contains(scalar.value)
                || extraChinesePunctuation.contains(scalar)
        }
    }

    private func assertEnglishOnly(
        _ text: String,
        context: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertFalse(
            text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            "English copy should not be empty (\(context))",
            file: file,
            line: line
        )
        XCTAssertFalse(
            containsCJKOrChinesePunctuation(text),
            "English copy must not contain CJK or Chinese punctuation (\(context)): \(text)",
            file: file,
            line: line
        )
    }

    private func assertChineseOnly(
        _ text: String,
        context: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertFalse(
            text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            "Chinese copy should not be empty (\(context))",
            file: file,
            line: line
        )
        XCTAssertTrue(
            containsHanCharacter(text),
            "Chinese copy must contain Simplified Chinese characters (\(context)): \(text)",
            file: file,
            line: line
        )
    }

    private func assertBilingualPair(
        zhHans: String,
        en: String,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        assertChineseOnly(zhHans, context: "\(context) [zh-Hans]", file: file, line: line)
        assertEnglishOnly(en, context: "\(context) [en]", file: file, line: line)
        XCTAssertNotEqual(
            zhHans,
            en,
            "zh-Hans and en strings must differ (\(context))",
            file: file,
            line: line
        )
    }

    private func captureBilingual(
        _ producer: () -> String,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> (zhHans: String, en: String) {
        let zh = AuraLocalizationContext.withLanguage(.zhHans) { producer() }
        let en = AuraLocalizationContext.withLanguage(.en) { producer() }
        assertBilingualPair(zhHans: zh, en: en, context: context, file: file, line: line)
        return (zh, en)
    }

    private func captureBilingualError(
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ operation: () throws -> Void
    ) {
        func run(in language: ResolvedAuraLanguage) -> String {
            AuraLocalizationContext.withLanguage(language) {
                do {
                    try operation()
                    XCTFail("Expected error to be thrown (\(context)) [\(language.rawValue)]", file: file, line: line)
                    return ""
                } catch {
                    guard let localized = (error as? LocalizedError)?.errorDescription else {
                        XCTFail("Error must conform to LocalizedError with errorDescription (\(context)): \(error)", file: file, line: line)
                        return ""
                    }
                    return localized
                }
            }
        }
        let zh = run(in: .zhHans)
        let en = run(in: .en)
        assertBilingualPair(zhHans: zh, en: en, context: context, file: file, line: line)
    }

    // MARK: - Default Context & Scoped Restoration

    func testDefaultLocalizationContextRemainsZhHans() {
        XCTAssertEqual(AuraLocalizationContext.currentLanguage, .zhHans)

        let inner = AuraLocalizationContext.withLanguage(.en) {
            XCTAssertEqual(AuraLocalizationContext.currentLanguage, .en)
            return AuraLocalizationContext.localized(zhHans: "中文", en: "English")
        }
        XCTAssertEqual(inner, "English")
        XCTAssertEqual(AuraLocalizationContext.currentLanguage, .zhHans)
    }

    // MARK: - CursorRole (All 17 Roles)

    func testAllCursorRolesBilingualCopy() {
        XCTAssertEqual(CursorRole.allCases.count, 17)

        for role in CursorRole.allCases {
            _ = captureBilingual({ role.displayName }, context: "CursorRole.\(role.rawValue).displayName")
            _ = captureBilingual({ role.shortBadgeName }, context: "CursorRole.\(role.rawValue).shortBadgeName")
            _ = captureBilingual({ role.applyActionTitle }, context: "CursorRole.\(role.rawValue).applyActionTitle")
            _ = captureBilingual({ role.restoreActionTitle }, context: "CursorRole.\(role.rawValue).restoreActionTitle")
        }

        // Verify legacy Chinese contracts preserved verbatim
        AuraLocalizationContext.withLanguage(.zhHans) {
            XCTAssertEqual(CursorRole.arrow.displayName, "常规选择（箭头）")
            XCTAssertEqual(CursorRole.handwriting.applyActionTitle, "macOS 无对应系统光标")
        }
    }

    // MARK: - CursorVisualEffect Presets (7 Tint + 6 Style)

    func testVisualEffectPresetsDynamicLocalizationAndStableKeys() {
        let zhTints = AuraLocalizationContext.withLanguage(.zhHans) { CursorVisualEffect.tintPresets }
        let enTints = AuraLocalizationContext.withLanguage(.en) { CursorVisualEffect.tintPresets }
        XCTAssertEqual(zhTints.count, 7)
        XCTAssertEqual(enTints.count, 7)

        for (zh, en) in zip(zhTints, enTints) {
            XCTAssertEqual(zh.id, en.id)
            XCTAssertEqual(zh.hex, en.hex)
            assertBilingualPair(zhHans: zh.name, en: en.name, context: "tintPreset.\(zh.hex)")
        }

        let zhStyles = AuraLocalizationContext.withLanguage(.zhHans) { CursorVisualEffect.stylePresets }
        let enStyles = AuraLocalizationContext.withLanguage(.en) { CursorVisualEffect.stylePresets }
        XCTAssertEqual(zhStyles.count, 6)
        XCTAssertEqual(enStyles.count, 6)

        for (zh, en) in zip(zhStyles, enStyles) {
            XCTAssertEqual(zh.id, en.id)
            XCTAssertEqual(zh.effect, en.effect)
            assertBilingualPair(zhHans: zh.name, en: en.name, context: "stylePreset.\(zh.id).name")
            assertBilingualPair(zhHans: zh.subtitle, en: en.subtitle, context: "stylePreset.\(zh.id).subtitle")
        }
    }

    // MARK: - AppCursorRule & Recommended Presets

    func testAppCursorRuleModesSummariesAndRecommendedPresets() {
        for mode in AppRuleActionMode.allCases {
            _ = captureBilingual({ mode.displayName }, context: "AppRuleActionMode.\(mode.rawValue)")

            let unassignedRule = AppCursorRule(
                bundleIdentifier: "com.example.app",
                appName: "Example",
                mode: mode,
                targetLabel: nil
            )
            _ = captureBilingual({ unassignedRule.actionSummary }, context: "AppCursorRule.summary.nil.\(mode.rawValue)")

            let labeledRule = AppCursorRule(
                bundleIdentifier: "com.example.app",
                appName: "Example",
                mode: mode,
                targetLabel: "Geek Dark"
            )
            _ = captureBilingual({ labeledRule.actionSummary }, context: "AppCursorRule.summary.labeled.\(mode.rawValue)")
        }

        let zhRecommended = AuraLocalizationContext.withLanguage(.zhHans) { AppCursorRulePreset.recommended }
        let enRecommended = AuraLocalizationContext.withLanguage(.en) { AppCursorRulePreset.recommended }
        XCTAssertEqual(zhRecommended.count, 5)
        XCTAssertEqual(enRecommended.count, 5)

        for (zh, en) in zip(zhRecommended, enRecommended) {
            XCTAssertEqual(zh.id, en.id)
            XCTAssertEqual(zh.bundleIdentifier, en.bundleIdentifier)
            XCTAssertEqual(zh.appName, en.appName)
            XCTAssertEqual(zh.defaultMode, en.defaultMode)
            assertBilingualPair(zhHans: zh.category, en: en.category, context: "AppCursorRulePreset.\(zh.id).category")
        }
    }

    // MARK: - BuiltinStarterPacks (Cached SVG + Dynamic Metadata)

    func testBuiltinStarterPacksDynamicLocalizationAndCachedSVGBytes() {
        let zhPacks = AuraLocalizationContext.withLanguage(.zhHans) { BuiltinStarterPacks.all }
        let enPacks = AuraLocalizationContext.withLanguage(.en) { BuiltinStarterPacks.all }
        XCTAssertEqual(zhPacks.count, 2)
        XCTAssertEqual(enPacks.count, 2)

        for (zh, en) in zip(zhPacks, enPacks) {
            XCTAssertEqual(zh.id, en.id)
            XCTAssertEqual(zh.name, en.name)
            assertBilingualPair(zhHans: zh.schemeName, en: en.schemeName, context: "BuiltinStarterPack.\(zh.id).schemeName")
            assertBilingualPair(zhHans: zh.subtitle, en: en.subtitle, context: "BuiltinStarterPack.\(zh.id).subtitle")

            XCTAssertEqual(zh.cursors.count, en.cursors.count)
            for (zhCursor, enCursor) in zip(zh.cursors, en.cursors) {
                XCTAssertEqual(zhCursor.id, enCursor.id)
                XCTAssertEqual(zhCursor.role, enCursor.role)
                XCTAssertEqual(zhCursor.fileName, enCursor.fileName)
                XCTAssertEqual(zhCursor.svgData, enCursor.svgData)
            }
        }
    }

    // MARK: - AccessibilityPointerConflict

    func testAccessibilityPointerConflictSummaryMessage() {
        let conflict = AccessibilityPointerConflict(hasCustomFill: true, hasCustomOutline: false)
        _ = captureBilingual({ conflict.summaryMessage }, context: "AccessibilityPointerConflict.summaryMessage")
    }

    // MARK: - Format 1: .cur Parser Errors

    func testCurParseErrorsBilingual() {
        captureBilingualError(context: "Cur.empty") {
            _ = try CurParser.parse(Data())
        }
        captureBilingualError(context: "Cur.notCursor") {
            _ = try CurParser.parse(Data([0, 0, 1, 0, 1, 0]))
        }
        captureBilingualError(context: "Cur.invalidDirectory") {
            _ = try CurParser.parse(Data([0, 0, 2, 0, 1, 0, 32, 32]))
        }
        // Directory entry whose offset exceeds data bounds
        var badOffset = Data([0, 0, 2, 0, 1, 0])
        badOffset.append(contentsOf: [32, 32, 0, 0, 0, 0, 0, 0, 64, 0, 0, 0, 200, 0, 0, 0])
        captureBilingualError(context: "Cur.invalidEntry.bounds") {
            _ = try CurParser.parse(badOffset)
        }

        let allErrors: [CurParseError] = [
            .fileTooLarge(12_000_000),
            .empty,
            .notCursor,
            .tooManyEntries(300),
            .invalidDirectory,
            .imageTooLarge(width: 2048, height: 2048),
            .imageDecodeFailed
        ]
        for (idx, err) in allErrors.enumerated() {
            _ = captureBilingual({ err.errorDescription ?? "" }, context: "CurParseError[\(idx)]")
        }
    }

    // MARK: - Format 2: .ani Parser Errors

    func testAniParseErrorsBilingual() {
        captureBilingualError(context: "Ani.empty") {
            _ = try AniParser.parse(Data())
        }
        captureBilingualError(context: "Ani.notAni") {
            _ = try AniParser.parse(Data("NOT_A_RIFF_FILE".utf8))
        }
        // Truncated RIFF length exceeding data
        var badRiff = Data("RIFF".utf8)
        badRiff.append(contentsOf: [0xFF, 0x00, 0x00, 0x00])
        badRiff.append(contentsOf: "ACON".utf8)
        captureBilingualError(context: "Ani.truncatedRiff") {
            _ = try AniParser.parse(badRiff)
        }
        // Valid RIFF/ACON without anih chunk
        var noAnih = Data("RIFF".utf8)
        noAnih.append(contentsOf: [0x04, 0x00, 0x00, 0x00])
        noAnih.append(contentsOf: "ACON".utf8)
        captureBilingualError(context: "Ani.missingAnih") {
            _ = try AniParser.parse(noAnih)
        }

        let allErrors: [AniParseError] = [
            .fileTooLarge(12_000_000),
            .empty,
            .notAni,
            .noFrames,
            .tooManyFrames(501),
            .tooManySteps(501)
        ]
        for (idx, err) in allErrors.enumerated() {
            _ = captureBilingual({ err.errorDescription ?? "" }, context: "AniParseError[\(idx)]")
        }
    }

    // MARK: - Format 3: Install.inf Parser Errors & Warnings

    func testInfParserErrorsWarningsAndFallbackNameBilingual() throws {
        captureBilingualError(context: "Inf.empty") {
            _ = try InfParser.parse(Data())
        }
        captureBilingualError(context: "Inf.noValidSchemes") {
            _ = try InfParser.parse(Data("[Version]\nsignature=\"$CHICAGO$\"\n".utf8))
        }
        _ = captureBilingual({ InfParserError.fileTooLarge(2_000_000).errorDescription ?? "" }, context: "Inf.fileTooLarge")

        // Fallback scheme name & warnings (ignored [RunOnce] + fallback from [Strings])
        let fallbackInf = Data("""
        [RunOnce]
        cmd = calc.exe
        [Strings]
        pointer = arrow.cur
        """.utf8)

        let zhResult = try AuraLocalizationContext.withLanguage(.zhHans) {
            try InfParser.parse(fallbackInf)
        }
        let enResult = try AuraLocalizationContext.withLanguage(.en) {
            try InfParser.parse(fallbackInf)
        }

        assertBilingualPair(
            zhHans: zhResult.schemes[0].name,
            en: enResult.schemes[0].name,
            context: "Inf.defaultFallbackSchemeName"
        )
        XCTAssertEqual(zhResult.warnings.count, enResult.warnings.count)
        XCTAssertFalse(zhResult.warnings.isEmpty)
        for (idx, pair) in zip(zhResult.warnings, enResult.warnings).enumerated() {
            assertBilingualPair(zhHans: pair.0, en: pair.1, context: "Inf.globalWarning[\(idx)]")
        }
        XCTAssertEqual(zhResult.schemes[0].warnings.count, enResult.schemes[0].warnings.count)
        XCTAssertFalse(zhResult.schemes[0].warnings.isEmpty)
        for (idx, pair) in zip(zhResult.schemes[0].warnings, enResult.schemes[0].warnings).enumerated() {
            assertBilingualPair(zhHans: pair.0, en: pair.1, context: "Inf.schemeWarning[\(idx)]")
        }

        // Unreadable scheme name + out-of-range slot warnings
        let extraSlotInf = Data("""
        [Version]
        signature="$CHICAGO$"
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","",,",a.cur,b.cur,c.cur,d.cur,e.cur,f.cur,g.cur,h.cur,i.cur,j.cur,k.cur,l.cur,m.cur,n.cur,o.cur,p.cur,q.cur,r.cur"
        """.utf8)
        let zhSlot = try AuraLocalizationContext.withLanguage(.zhHans) { try InfParser.parse(extraSlotInf) }
        let enSlot = try AuraLocalizationContext.withLanguage(.en) { try InfParser.parse(extraSlotInf) }
        XCTAssertGreaterThanOrEqual(zhSlot.schemes[0].warnings.count, 2)
        XCTAssertEqual(zhSlot.schemes[0].warnings.count, enSlot.schemes[0].warnings.count)
        for (idx, pair) in zip(zhSlot.schemes[0].warnings, enSlot.schemes[0].warnings).enumerated() {
            assertBilingualPair(zhHans: pair.0, en: pair.1, context: "Inf.extraSlotWarning[\(idx)]")
        }
    }

    // MARK: - Format 4: Folder Pack Importer Errors, Warnings & Skips

    func testFolderPackImporterErrorsAndSkipsBilingual() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AuraCursor-i18n-folder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Not a directory
        let missingURL = tempDir.appendingPathComponent("nonexistent")
        captureBilingualError(context: "Folder.notADirectory") {
            _ = try FolderPackImporter.inspect(folderURL: missingURL)
        }

        // Missing Install.inf
        captureBilingualError(context: "Folder.missingInstallInf") {
            _ = try FolderPackImporter.inspect(folderURL: tempDir)
        }

        // Symlink Install.inf -> FolderPackError.unsafeInfFile
        let symlinkInfDir = tempDir.appendingPathComponent("symlink-inf", isDirectory: true)
        try FileManager.default.createDirectory(at: symlinkInfDir, withIntermediateDirectories: true)
        let realInf = tempDir.appendingPathComponent("real.inf")
        try Data("[Version]\n".utf8).write(to: realInf)
        try FileManager.default.createSymbolicLink(
            at: symlinkInfDir.appendingPathComponent("Install.inf"),
            withDestinationURL: realInf
        )
        captureBilingualError(context: "Folder.unsafeSymlinkInf") {
            _ = try FolderPackImporter.inspect(folderURL: symlinkInfDir)
        }

        // Folder with path traversal, missing file, valid non-arrow cursor (triggers no-arrow warning & dedup skip)
        let validCur = try makeValidCurData()
        try validCur.write(to: tempDir.appendingPathComponent("hand.cur"))
        let infText = """
        [Version]
        signature="$CHICAGO$"
        [Scheme.Reg]
        HKCU,"Control Panel\\Cursors\\Schemes","Demo",,"../escape.cur,missing.cur,,,,hand.cur,,,,,,,,,hand.cur"
        """
        try Data(infText.utf8).write(to: tempDir.appendingPathComponent("Install.inf"))

        let zhOutcome = try AuraLocalizationContext.withLanguage(.zhHans) {
            let inspection = try FolderPackImporter.inspect(folderURL: tempDir)
            return try FolderPackImporter.importScheme(inspection.parseResult.schemes[0], from: inspection)
        }
        let enOutcome = try AuraLocalizationContext.withLanguage(.en) {
            let inspection = try FolderPackImporter.inspect(folderURL: tempDir)
            return try FolderPackImporter.importScheme(inspection.parseResult.schemes[0], from: inspection)
        }

        XCTAssertFalse(zhOutcome.warnings.isEmpty)
        XCTAssertEqual(zhOutcome.warnings.count, enOutcome.warnings.count)
        for (idx, pair) in zip(zhOutcome.warnings, enOutcome.warnings).enumerated() {
            assertBilingualPair(zhHans: pair.0, en: pair.1, context: "Folder.warning[\(idx)]")
        }
        XCTAssertEqual(zhOutcome.skipped.count, 3)
        XCTAssertEqual(enOutcome.skipped.count, 3)
        for (idx, pair) in zip(zhOutcome.skipped, enOutcome.skipped).enumerated() {
            assertBilingualPair(zhHans: pair.0.reason, en: pair.1.reason, context: "Folder.skipped[\(idx)]")
        }
    }

    // MARK: - Format 5: .zip Archive Reader & Importer Errors

    func testZipPackErrorsAndSkipsBilingual() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AuraCursor-i18n-zip-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Unreadable (missing file)
        let missingZip = tempDir.appendingPathComponent("missing.zip")
        captureBilingualError(context: "Zip.unreadable") {
            let inspect = try ZipPackImporter.inspect(zipURL: missingZip)
            inspect.cleanup()
        }

        // Corrupted (too small)
        let tinyZip = tempDir.appendingPathComponent("tiny.zip")
        try Data("bad".utf8).write(to: tinyZip)
        captureBilingualError(context: "Zip.corruptedSmall") {
            let inspect = try ZipPackImporter.inspect(zipURL: tinyZip)
            inspect.cleanup()
        }

        // Nested zip only
        let nestedZip = tempDir.appendingPathComponent("nested.zip")
        try makeStoredZip(entries: [("inner.zip", Data("PK".utf8))]).write(to: nestedZip)
        captureBilingualError(context: "Zip.onlyNestedZipFound") {
            let inspect = try ZipPackImporter.inspect(zipURL: nestedZip)
            inspect.cleanup()
        }

        // Invalid .cur inside zip -> skipped reason + noValidCursors
        let brokenCurZip = tempDir.appendingPathComponent("broken-cur.zip")
        try makeStoredZip(entries: [("broken.cur", Data([0, 0, 1, 0, 1, 0]))]).write(to: brokenCurZip)
        func runBrokenCurZip(in lang: ResolvedAuraLanguage) throws -> (errDesc: String, skipReason: String) {
            try AuraLocalizationContext.withLanguage(lang) {
                let inspect = try ZipPackImporter.inspect(zipURL: brokenCurZip)
                defer { inspect.cleanup() }
                do {
                    _ = try ZipPackImporter.importContents(from: inspect)
                    XCTFail("Expected noValidCursors error")
                    return ("", "")
                } catch let error as ZipPackError {
                    guard case .noValidCursors(let skipped) = error, let first = skipped.first else {
                        XCTFail("Unexpected ZipPackError: \(error)")
                        return ("", "")
                    }
                    return (error.errorDescription ?? "", first.reason)
                }
            }
        }
        let zhZip = try runBrokenCurZip(in: .zhHans)
        let enZip = try runBrokenCurZip(in: .en)
        assertBilingualPair(zhHans: zhZip.errDesc, en: enZip.errDesc, context: "Zip.noValidCursors")
        assertBilingualPair(zhHans: zhZip.skipReason, en: enZip.skipReason, context: "Zip.skippedInvalidCur")

        let staticErrors: [ZipPackError] = [
            .encryptedArchive,
            .tooManyEntries(limit: 200),
            .totalSizeExceeded(limitBytes: 100 * 1024 * 1024),
            .suspiciousCompressionRatio,
            .onlyNestedZipFound
        ]
        for (idx, err) in staticErrors.enumerated() {
            _ = captureBilingual({ err.errorDescription ?? "" }, context: "ZipPackError[\(idx)]")
        }
    }

    // MARK: - Format 6: .cape Parser Errors & Fallback Name

    func testCapeParseErrorsAndFallbackNameBilingual() throws {
        captureBilingualError(context: "Cape.empty") {
            _ = try CapeParser.parse(Data())
        }
        captureBilingualError(context: "Cape.invalidPlist") {
            _ = try CapeParser.parse(Data("not a plist".utf8))
        }
        let noValidPlist = try PropertyListSerialization.data(
            fromPropertyList: ["Cursors": ["Arrow": ["FrameCount": 1]]],
            format: .xml,
            options: 0
        )
        captureBilingualError(context: "Cape.noValidCursors") {
            _ = try CapeParser.parse(noValidPlist)
        }

        // Valid cape without CapeName + one broken entry -> tests fallback capeName + skipped entry reason
        let png = try makeSolidPNGData(width: 16, height: 16)
        let mixedCape = try PropertyListSerialization.data(
            fromPropertyList: [
                "Cursors": [
                    "com.apple.coregraphics.Arrow": [
                        "FrameCount": 1,
                        "FrameDuration": 0.0,
                        "HotSpotX": 0.0,
                        "HotSpotY": 0.0,
                        "PointsWide": 16.0,
                        "PointsHigh": 16.0,
                        "Representations": [png]
                    ],
                    "BrokenKey": [
                        "FrameCount": 1
                    ]
                ]
            ],
            format: .xml,
            options: 0
        )
        let zhCape = try AuraLocalizationContext.withLanguage(.zhHans) { try CapeParser.parse(mixedCape) }
        let enCape = try AuraLocalizationContext.withLanguage(.en) { try CapeParser.parse(mixedCape) }
        assertBilingualPair(zhHans: zhCape.capeName, en: enCape.capeName, context: "Cape.defaultFallbackName")
        XCTAssertEqual(zhCape.skipped.count, 1)
        XCTAssertEqual(enCape.skipped.count, 1)
        assertBilingualPair(
            zhHans: zhCape.skipped[0].reason,
            en: enCape.skipped[0].reason,
            context: "Cape.skippedMissingRepresentations"
        )

        let staticErrors: [CapeParseError] = [
            .fileTooLarge(60_000_000),
            .tooManyCursors(65)
        ]
        for (idx, err) in staticErrors.enumerated() {
            _ = captureBilingual({ err.errorDescription ?? "" }, context: "CapeParseError[\(idx)]")
        }
    }

    // MARK: - Format 7: Linux Xcursor Errors & Theme Symlink Protection

    func testXcursorErrorsAndThemeSkipsBilingual() throws {
        captureBilingualError(context: "Xcursor.empty") {
            _ = try XcursorParser.parseAndConvert(Data(), sourceName: "left_ptr", role: .arrow)
        }
        captureBilingualError(context: "Xcursor.notXcursor") {
            _ = try XcursorParser.parseAndConvert(Data("NOPE123456789012".utf8), sourceName: "left_ptr", role: .arrow)
        }
        captureBilingualError(context: "Xcursor.truncatedHeader") {
            _ = try XcursorParser.parseAndConvert(Data("Xcur1234".utf8), sourceName: "left_ptr", role: .arrow)
        }
        // Xcur header claiming 1 TOC entry but truncated TOC table
        var truncatedToc = Data("Xcur".utf8)
        truncatedToc.append(contentsOf: [16, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0])
        captureBilingualError(context: "Xcursor.truncatedToc") {
            _ = try XcursorParser.parseAndConvert(truncatedToc, sourceName: "left_ptr", role: .arrow)
        }

        let staticErrors: [XcursorError] = [
            .fileTooLarge(25_000_000),
            .tooManyEntries(3000),
            .pixelBudgetExceeded,
            .encodedOutputTooLarge(11_000_000),
            .noValidCursors
        ]
        for (idx, err) in staticErrors.enumerated() {
            _ = captureBilingual({ err.errorDescription ?? "" }, context: "XcursorError[\(idx)]")
        }

        // Theme folder with one valid Xcursor + one symlink escaping root
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AuraCursor-i18n-xcur-\(UUID().uuidString)", isDirectory: true)
        let cursorsDir = tempDir.appendingPathComponent("cursors", isDirectory: true)
        try FileManager.default.createDirectory(at: cursorsDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try makeMinimalXcursorData().write(to: cursorsDir.appendingPathComponent("left_ptr"))
        try FileManager.default.createSymbolicLink(
            at: cursorsDir.appendingPathComponent("hand2"),
            withDestinationURL: URL(fileURLWithPath: "/etc/hosts")
        )

        let zhTheme = try AuraLocalizationContext.withLanguage(.zhHans) {
            try XcursorThemeImporter.importTheme(from: tempDir)
        }
        let enTheme = try AuraLocalizationContext.withLanguage(.en) {
            try XcursorThemeImporter.importTheme(from: tempDir)
        }
        XCTAssertEqual(zhTheme.skipped.count, 1)
        XCTAssertEqual(enTheme.skipped.count, 1)
        assertBilingualPair(
            zhHans: zhTheme.skipped[0].reason,
            en: enTheme.skipped[0].reason,
            context: "XcursorTheme.escapedSymlink"
        )
    }

    // MARK: - Format 8: PNG / GIF Media Converter Errors & Source Note

    func testMediaConverterErrorsAndSourceNoteBilingual() throws {
        captureBilingualError(context: "Media.empty") {
            _ = try MediaCursorConverter.convert(Data(), baseName: "test")
        }
        captureBilingualError(context: "Media.unsupported") {
            _ = try MediaCursorConverter.convert(Data("not an image".utf8), baseName: "test")
        }

        let pngData = try makeSolidPNGData(width: 16, height: 16)
        let zhRes = try AuraLocalizationContext.withLanguage(.zhHans) {
            try MediaCursorConverter.convert(pngData, baseName: "icon")
        }
        let enRes = try AuraLocalizationContext.withLanguage(.en) {
            try MediaCursorConverter.convert(pngData, baseName: "icon")
        }
        assertBilingualPair(zhHans: zhRes.sourceNote, en: enRes.sourceNote, context: "Media.png.sourceNote")

        let gifData = try makeAnimatedGIFData(width: 16, height: 16, frameCount: 2)
        let zhGifRes = try AuraLocalizationContext.withLanguage(.zhHans) {
            try MediaCursorConverter.convert(gifData, baseName: "spin")
        }
        let enGifRes = try AuraLocalizationContext.withLanguage(.en) {
            try MediaCursorConverter.convert(gifData, baseName: "spin")
        }
        XCTAssertTrue(zhGifRes.isAnimated)
        XCTAssertTrue(enGifRes.isAnimated)
        assertBilingualPair(zhHans: zhGifRes.sourceNote, en: enGifRes.sourceNote, context: "Media.gif.sourceNote")

        let staticErrors: [MediaConvertError] = [
            .fileTooLarge(12_000_000),
            .tooManyFrames(201),
            .imageTooLarge(width: 2048, height: 2048),
            .decodeFailed,
            .encodedOutputTooLarge(12_000_000)
        ]
        for (idx, err) in staticErrors.enumerated() {
            _ = captureBilingual({ err.errorDescription ?? "" }, context: "MediaConvertError[\(idx)]")
        }
    }

    // MARK: - Format 9: .svg Parser Errors

    func testSvgParseErrorsBilingual() {
        captureBilingualError(context: "Svg.empty") {
            _ = try SvgParser.parse(Data())
        }
        captureBilingualError(context: "Svg.doctypeXXE") {
            _ = try SvgParser.parse(Data("<!DOCTYPE svg><svg></svg>".utf8))
        }
        captureBilingualError(context: "Svg.scriptTag") {
            _ = try SvgParser.parse(Data("<svg><script>alert(1)</script></svg>".utf8))
        }
        captureBilingualError(context: "Svg.eventAttribute") {
            _ = try SvgParser.parse(Data("<svg width=\"32\" height=\"32\"><rect onclick=\"x()\" width=\"10\" height=\"10\"/></svg>".utf8))
        }
        captureBilingualError(context: "Svg.externalHref") {
            _ = try SvgParser.parse(Data("<svg width=\"32\" height=\"32\"><a href=\"https://example.com\"><rect width=\"10\" height=\"10\"/></a></svg>".utf8))
        }
        captureBilingualError(context: "Svg.malformedXML") {
            _ = try SvgParser.parse(Data("<svg><rect></svg>".utf8))
        }
        captureBilingualError(context: "Svg.missingRootSvg") {
            _ = try SvgParser.parse(Data("<html><body></body></html>".utf8))
        }
        captureBilingualError(context: "Svg.emptyGraphics") {
            _ = try SvgParser.parse(Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\"></svg>".utf8))
        }

        let staticErrors: [SvgError] = [
            .fileTooLarge(limitBytes: SvgParser.maxFileSize),
            .tooManyElements(limit: SvgParser.maxElementCount),
            .nestingTooDeep(limit: SvgParser.maxNestingDepth),
            .emptyGraphics
        ]
        for (idx, err) in staticErrors.enumerated() {
            _ = captureBilingual({ err.errorDescription ?? "" }, context: "SvgError[\(idx)]")
        }
    }

    // MARK: - Fixture Builders

    private func makeSolidPNGData(width: Int, height: Int) throws -> Data {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            XCTFail("Failed to create CGContext for fixture PNG")
            return Data()
        }
        ctx.setFillColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try XCTUnwrap(ctx.makeImage())
        let out = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return out as Data
    }

    private func makeAnimatedGIFData(width: Int, height: Int, frameCount: Int) throws -> Data {
        let out = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(out, UTType.gif.identifier as CFString, frameCount, nil))
        let gifProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
        ]
        CGImageDestinationSetProperties(dest, gifProps as CFDictionary)
        let frameProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]
        ]
        for idx in 0..<frameCount {
            let ctx = try XCTUnwrap(CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            let shade = CGFloat(idx + 1) / CGFloat(frameCount + 1)
            ctx.setFillColor(red: shade, green: 0.4, blue: 0.9, alpha: 1.0)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let img = try XCTUnwrap(ctx.makeImage())
            CGImageDestinationAddImage(dest, img, frameProps as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return out as Data
    }

    private func makeValidCurData() throws -> Data {
        let png = try makeSolidPNGData(width: 16, height: 16)
        var data = Data([0, 0, 2, 0, 1, 0])
        data.append(contentsOf: [16, 16, 0, 0, 2, 0, 2, 0])
        appendLE32(&data, UInt32(png.count))
        appendLE32(&data, 22)
        data.append(png)
        return data
    }

    private func makeMinimalXcursorData() -> Data {
        var data = Data("Xcur".utf8)
        appendLE32(&data, 16) // header size
        appendLE32(&data, 0x00010000) // version
        appendLE32(&data, 1) // ntoc

        let chunkOffset: UInt32 = 16 + 12
        appendLE32(&data, XcursorParser.imageChunkType) // type
        appendLE32(&data, 16) // subtype (nominal size)
        appendLE32(&data, chunkOffset) // position

        // Image chunk header (36 bytes) + 4x4 pixels (64 bytes)
        appendLE32(&data, 36) // chunk header size
        appendLE32(&data, XcursorParser.imageChunkType)
        appendLE32(&data, 16) // subtype
        appendLE32(&data, 1) // version
        appendLE32(&data, 4) // width
        appendLE32(&data, 4) // height
        appendLE32(&data, 1) // xhot
        appendLE32(&data, 1) // yhot
        appendLE32(&data, 50) // delay ms
        data.append(Data(repeating: 0xFF, count: 4 * 4 * 4))
        return data
    }

    private func makeStoredZip(entries: [(name: String, data: Data)]) -> Data {
        var localArea = Data()
        var centralDir = Data()

        for (name, payload) in entries {
            let nameBytes = Data(name.utf8)
            let localOffset = UInt32(localArea.count)

            // Local file header
            appendLE32(&localArea, 0x04034b50)
            appendLE16(&localArea, 20) // version needed
            appendLE16(&localArea, 0x0800) // UTF-8 flag
            appendLE16(&localArea, 0) // method: store
            appendLE16(&localArea, 0) // time
            appendLE16(&localArea, 0) // date
            appendLE32(&localArea, 0) // crc32 (reader does not require crc)
            appendLE32(&localArea, UInt32(payload.count))
            appendLE32(&localArea, UInt32(payload.count))
            appendLE16(&localArea, UInt16(nameBytes.count))
            appendLE16(&localArea, 0) // extra length
            localArea.append(nameBytes)
            localArea.append(payload)

            // Central directory header
            appendLE32(&centralDir, 0x02014b50)
            appendLE16(&centralDir, 20) // version made by
            appendLE16(&centralDir, 20) // version needed
            appendLE16(&centralDir, 0x0800) // UTF-8 flag
            appendLE16(&centralDir, 0) // method: store
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE32(&centralDir, 0)
            appendLE32(&centralDir, UInt32(payload.count))
            appendLE32(&centralDir, UInt32(payload.count))
            appendLE16(&centralDir, UInt16(nameBytes.count))
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE32(&centralDir, 0)
            appendLE32(&centralDir, localOffset)
            centralDir.append(nameBytes)
        }

        let cdOffset = UInt32(localArea.count)
        let cdSize = UInt32(centralDir.count)

        var archive = Data()
        archive.append(localArea)
        archive.append(centralDir)

        // End of Central Directory (EOCD)
        appendLE32(&archive, 0x06054b50)
        appendLE16(&archive, 0)
        appendLE16(&archive, 0)
        appendLE16(&archive, UInt16(entries.count))
        appendLE16(&archive, UInt16(entries.count))
        appendLE32(&archive, cdSize)
        appendLE32(&archive, cdOffset)
        appendLE16(&archive, 0)
        return archive
    }

    private func appendLE16(_ data: inout Data, _ value: UInt16) {
        var le = value.littleEndian
        data.append(Data(bytes: &le, count: 2))
    }

    private func appendLE32(_ data: inout Data, _ value: UInt32) {
        var le = value.littleEndian
        data.append(Data(bytes: &le, count: 4))
    }
}
