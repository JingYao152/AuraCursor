import XCTest
@testable import AuraCursorCore

final class AppCursorRuleTests: XCTestCase {
    func testBundleIDNormalizationAndCaseInsensitiveMatch() {
        let rule = AppCursorRule(
            bundleIdentifier: "  Com.Figma.Desktop ",
            appName: "Figma",
            mode: .fallbackToSystem
        )
        XCTAssertEqual(rule.bundleIdentifier, "com.figma.desktop")

        let config = AppCursorRuleConfig(isEnabled: true, rules: [rule])
        let matched = AppCursorRuleEngine.matchingRule(
            for: "COM.FIGMA.DESKTOP",
            selfBundleID: "com.auracursor.app",
            config: config
        )
        XCTAssertEqual(matched?.id, rule.id)
    }

    func testIgnoresSelfAppDisabledRuleAndGlobalDisabled() {
        let selfRule = AppCursorRule(bundleIdentifier: "com.auracursor.app", appName: "AuraCursor")
        let disabledRule = AppCursorRule(bundleIdentifier: "com.vmware.fusion", appName: "VMware", isEnabled: false)
        let activeRule = AppCursorRule(bundleIdentifier: "com.microsoft.rdc.macos", appName: "Windows App", isEnabled: true)

        let enabledConfig = AppCursorRuleConfig(isEnabled: true, rules: [selfRule, disabledRule, activeRule])
        XCTAssertNil(AppCursorRuleEngine.matchingRule(
            for: "com.auracursor.app",
            selfBundleID: "com.auracursor.app",
            config: enabledConfig
        ))
        XCTAssertNil(AppCursorRuleEngine.matchingRule(
            for: "com.vmware.fusion",
            selfBundleID: "com.auracursor.app",
            config: enabledConfig
        ))
        XCTAssertEqual(
            AppCursorRuleEngine.matchingRule(
                for: "com.microsoft.rdc.macos",
                selfBundleID: "com.auracursor.app",
                config: enabledConfig
            )?.id,
            activeRule.id
        )

        let globalDisabledConfig = AppCursorRuleConfig(isEnabled: false, rules: [activeRule])
        XCTAssertNil(AppCursorRuleEngine.matchingRule(
            for: "com.microsoft.rdc.macos",
            selfBundleID: "com.auracursor.app",
            config: globalDisabledConfig
        ))
    }

    func testUpsertDeduplicatesByNormalizedBundleID() {
        let first = AppCursorRule(bundleIdentifier: "com.figma.Desktop", appName: "Figma", mode: .fallbackToSystem)
        let entryID = UUID()
        let second = AppCursorRule(
            bundleIdentifier: "COM.FIGMA.DESKTOP",
            appName: "Figma",
            mode: .applyEntry,
            targetEntryID: entryID,
            targetLabel: "precision.cur"
        )
        let list = AppCursorRuleEngine.upsert(second, in: [first])
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].mode, .applyEntry)
        XCTAssertEqual(list[0].targetEntryID, entryID)
    }

    func testStorePersistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("auracursor-rules-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = AppCursorRuleStore(baseDirectory: tempDir)
        XCTAssertEqual(store.load(), .default)

        let packID = UUID()
        let config = AppCursorRuleConfig(
            isEnabled: true,
            rules: [
                AppCursorRule(bundleIdentifier: "com.figma.Desktop", appName: "Figma", mode: .fallbackToSystem),
                AppCursorRule(
                    bundleIdentifier: "org.blenderfoundation.blender",
                    appName: "Blender",
                    mode: .applyPack,
                    targetPackID: packID,
                    targetLabel: "PrecisionPack"
                )
            ]
        )
        store.save(config)
        let loaded = store.load()
        XCTAssertEqual(loaded.isEnabled, true)
        XCTAssertEqual(loaded.rules.count, 2)
        XCTAssertEqual(loaded.rules[1].targetPackID, packID)

        store.clear()
        XCTAssertEqual(store.load(), .default)
    }

    func testRecommendedPresetsHaveUniqueBundleIDs() {
        let presets = AppCursorRulePreset.recommended
        XCTAssertGreaterThanOrEqual(presets.count, 5)
        let ids = presets.map(\.bundleIdentifier)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testIsTargetMissingDetectsDeletedEntryOrPack() {
        let validEntryID = UUID()
        let deletedEntryID = UUID()
        let validPackID = UUID()
        let deletedPackID = UUID()

        let fallbackRule = AppCursorRule(bundleIdentifier: "com.figma.Desktop", appName: "Figma", mode: .fallbackToSystem)
        XCTAssertFalse(AppCursorRuleEngine.isTargetMissing(rule: fallbackRule, availableEntryIDs: [], availablePackIDs: []))

        let validEntryRule = AppCursorRule(bundleIdentifier: "com.figma.Desktop", appName: "Figma", mode: .applyEntry, targetEntryID: validEntryID)
        let missingEntryRule = AppCursorRule(bundleIdentifier: "com.figma.Desktop", appName: "Figma", mode: .applyEntry, targetEntryID: deletedEntryID)
        let nilEntryRule = AppCursorRule(bundleIdentifier: "com.figma.Desktop", appName: "Figma", mode: .applyEntry, targetEntryID: nil)
        XCTAssertFalse(AppCursorRuleEngine.isTargetMissing(rule: validEntryRule, availableEntryIDs: [validEntryID], availablePackIDs: []))
        XCTAssertTrue(AppCursorRuleEngine.isTargetMissing(rule: missingEntryRule, availableEntryIDs: [validEntryID], availablePackIDs: []))
        XCTAssertTrue(AppCursorRuleEngine.isTargetMissing(rule: nilEntryRule, availableEntryIDs: [validEntryID], availablePackIDs: []))

        let validPackRule = AppCursorRule(bundleIdentifier: "org.blenderfoundation.blender", appName: "Blender", mode: .applyPack, targetPackID: validPackID)
        let missingPackRule = AppCursorRule(bundleIdentifier: "org.blenderfoundation.blender", appName: "Blender", mode: .applyPack, targetPackID: deletedPackID)
        XCTAssertFalse(AppCursorRuleEngine.isTargetMissing(rule: validPackRule, availableEntryIDs: [], availablePackIDs: [validPackID]))
        XCTAssertTrue(AppCursorRuleEngine.isTargetMissing(rule: missingPackRule, availableEntryIDs: [], availablePackIDs: [validPackID]))
    }

    func testApplySchemeModeCompatibilityAndTargetMissing() throws {
        let schemeID = UUID()
        let missingSchemeID = UUID()

        // 1. 旧版不含 targetSchemeID 的 app-rules.json 向后兼容解码
        let legacyJSON = Data("""
        {
          "isEnabled": true,
          "rules": [
            {
              "id": "\(UUID().uuidString)",
              "bundleIdentifier": "com.figma.Desktop",
              "appName": "Figma",
              "mode": "fallbackToSystem",
              "isEnabled": true,
              "createdAt": 0
            }
          ]
        }
        """.utf8)
        let decodedLegacy = try JSONDecoder().decode(AppCursorRuleConfig.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.rules.count, 1)
        XCTAssertNil(decodedLegacy.rules[0].targetSchemeID)

        // 2. .applyScheme 编解码与 actionSummary
        let schemeRule = AppCursorRule(
            bundleIdentifier: "com.apple.dt.Xcode",
            appName: "Xcode",
            mode: .applyScheme,
            targetSchemeID: schemeID,
            targetLabel: "极客深色"
        )
        XCTAssertEqual(schemeRule.actionSummary, "切换方案：极客深色")
        let data = try JSONEncoder().encode(schemeRule)
        let decodedRule = try JSONDecoder().decode(AppCursorRule.self, from: data)
        XCTAssertEqual(decodedRule, schemeRule)

        // 3. 方案缺失校验
        let missingRule = AppCursorRule(
            bundleIdentifier: "com.apple.dt.Xcode",
            appName: "Xcode",
            mode: .applyScheme,
            targetSchemeID: missingSchemeID
        )
        let nilRule = AppCursorRule(
            bundleIdentifier: "com.apple.dt.Xcode",
            appName: "Xcode",
            mode: .applyScheme,
            targetSchemeID: nil
        )
        XCTAssertFalse(AppCursorRuleEngine.isTargetMissing(
            rule: schemeRule,
            availableEntryIDs: [],
            availablePackIDs: [],
            availableSchemeIDs: [schemeID]
        ))
        XCTAssertTrue(AppCursorRuleEngine.isTargetMissing(
            rule: missingRule,
            availableEntryIDs: [],
            availablePackIDs: [],
            availableSchemeIDs: [schemeID]
        ))
        XCTAssertTrue(AppCursorRuleEngine.isTargetMissing(
            rule: nilRule,
            availableEntryIDs: [],
            availablePackIDs: [],
            availableSchemeIDs: [schemeID]
        ))
    }
}
