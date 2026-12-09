import XCTest
@testable import AuraCursorCore

final class PreferencesAndSchemesTests: XCTestCase {
    func testPreferencesDefaultAndRoundTrip() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("auracursor-prefs-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = AuraPreferencesStore(baseDirectory: tempDir)
        let initial = store.load()
        XCTAssertFalse(initial.autoApplyOnDrop, "拖入即应用默认必须关闭")
        XCTAssertEqual(initial.libraryViewMode, .groupedByPack)
        XCTAssertEqual(initial.libraryFilter, .all)

        let updated = AuraPreferences(
            autoApplyOnDrop: true,
            libraryViewMode: .flat,
            libraryFilter: .needsCalibration,
            globalHotkeysEnabled: false
        )
        store.save(updated)
        XCTAssertEqual(store.load(), updated)

        // 旧版不含 globalHotkeysEnabled 字段的 JSON 应向后兼容默认开启全局热键
        let legacyJSON = Data(#"{"autoApplyOnDrop":false,"libraryFilter":"all","libraryViewMode":"flat"}"#.utf8)
        let decodedLegacy = try? JSONDecoder().decode(AuraPreferences.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy?.globalHotkeysEnabled, true)

        store.clear()
        XCTAssertEqual(store.load(), .default)
    }

    func testSavedSchemeStoreUpsertAndPersistence() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("auracursor-schemes-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = SavedSchemeStore(baseDirectory: tempDir)
        XCTAssertTrue(store.load().isEmpty)

        let arrowID = UUID()
        let handID = UUID()
        let first = SavedCursorScheme(
            name: "  深色日常  ",
            roleEntries: [
                CursorRole.arrow.rawValue: arrowID,
                CursorRole.hand.rawValue: handID,
                CursorRole.pin.rawValue: UUID() // macOS 无原生键，resolvedMap 应过滤
            ]
        )
        XCTAssertEqual(first.name, "深色日常")
        XCTAssertEqual(first.resolvedMap(), [.arrow: arrowID, .hand: handID])

        var list = SavedSchemeStore.upsert(first, in: [])
        let updated = SavedCursorScheme(
            name: "深色日常",
            roleEntries: [CursorRole.arrow.rawValue: arrowID]
        )
        list = SavedSchemeStore.upsert(updated, in: list)
        XCTAssertEqual(list.count, 1, "同名方案应覆盖更新而不是重复追加")

        store.save(list)
        let loaded = store.load()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].roleEntries[CursorRole.arrow.rawValue], arrowID)

        store.clear()
        XCTAssertTrue(store.load().isEmpty)
    }

    func testGlobalHotkeyShortcutFormattingAndValidation() {
        // 默认绑定与刻意保留的 ⌘⌥⇧⌃ 顺序
        XCTAssertEqual(GlobalHotkeyShortcut.defaultEmergencyRestore.displayString, "⌘⌥⇧R")
        XCTAssertEqual(GlobalHotkeyShortcut.defaultCycleScheme.displayString, "⌘⌥⇧S")
        XCTAssertNoThrow(try GlobalHotkeyShortcut.defaultEmergencyRestore.validate(against: .defaultCycleScheme).get())

        // 修饰键掩码归一化（剥离非支持的 CapsLock/Fn 等高位）
        let noisy = GlobalHotkeyShortcut(
            keyCode: 40, // K
            carbonModifiers: GlobalHotkeyShortcut.cmdFlag | GlobalHotkeyShortcut.optionFlag | 0xFFFF0000
        )
        XCTAssertEqual(noisy.carbonModifiers, GlobalHotkeyShortcut.cmdFlag | GlobalHotkeyShortcut.optionFlag)
        XCTAssertEqual(noisy.displayString, "⌘⌥K")
        XCTAssertNoThrow(try noisy.validate().get())

        // 离散功能键允许裸键与带修饰键
        let f1 = GlobalHotkeyShortcut(keyCode: 122, carbonModifiers: 0)
        let cmdF12 = GlobalHotkeyShortcut(keyCode: 111, carbonModifiers: GlobalHotkeyShortcut.cmdFlag)
        let f19 = GlobalHotkeyShortcut(keyCode: 80, carbonModifiers: 0)
        XCTAssertEqual(f1.displayString, "F1")
        XCTAssertEqual(cmdF12.displayString, "⌘F12")
        XCTAssertEqual(f19.displayString, "F19")
        XCTAssertNoThrow(try f1.validate().get())
        XCTAssertNoThrow(try cmdF12.validate().get())
        XCTAssertNoThrow(try f19.validate().get())

        func validationError(_ result: Result<Void, GlobalHotkeyValidationError>) -> GlobalHotkeyValidationError? {
            if case .failure(let error) = result { return error }
            return nil
        }

        // 拒绝裸字母键、仅 Shift、纯修饰键、Esc、未映射键码
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut(keyCode: 15, carbonModifiers: 0).validate()),
            .missingRequiredModifier
        )
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut(keyCode: 15, carbonModifiers: GlobalHotkeyShortcut.shiftFlag).validate()),
            .missingRequiredModifier
        )
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut(keyCode: 55, carbonModifiers: GlobalHotkeyShortcut.cmdFlag).validate()),
            .modifierOnlyKey
        )
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut(keyCode: 53, carbonModifiers: GlobalHotkeyShortcut.cmdFlag).validate()),
            .reservedEscapeKey
        )
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut(keyCode: 250, carbonModifiers: GlobalHotkeyShortcut.cmdFlag).validate()),
            .unsupportedKey
        )

        // 拒绝系统高危与单 ⌘ 常用编辑组合
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut(keyCode: 12, carbonModifiers: GlobalHotkeyShortcut.cmdFlag).validate()),
            .reservedSystemShortcut("⌘Q")
        )
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut(keyCode: 8, carbonModifiers: GlobalHotkeyShortcut.cmdFlag).validate()),
            .reservedSystemShortcut("⌘C")
        )
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut(keyCode: 13, carbonModifiers: GlobalHotkeyShortcut.cmdFlag).validate()),
            .reservedSystemShortcut("⌘W")
        )
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut(keyCode: 12, carbonModifiers: GlobalHotkeyShortcut.cmdFlag | GlobalHotkeyShortcut.controlFlag).validate()),
            .reservedSystemShortcut("⌘⌃Q")
        )

        // 拒绝两条动作重复绑定
        XCTAssertEqual(
            validationError(GlobalHotkeyShortcut.defaultEmergencyRestore.validate(against: .defaultEmergencyRestore)),
            .duplicateBinding
        )
    }

    func testPreferencesCustomHotkeysPersistenceAndTwoStageSanitization() throws {
        let customRestore = GlobalHotkeyShortcut(keyCode: 40, carbonModifiers: GlobalHotkeyShortcut.cmdFlag | GlobalHotkeyShortcut.optionFlag)
        let customCycle = GlobalHotkeyShortcut(keyCode: 111, carbonModifiers: GlobalHotkeyShortcut.cmdFlag)

        let prefs = AuraPreferences(
            emergencyRestoreHotkey: customRestore,
            cycleSchemeHotkey: customCycle
        )
        let encoded = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(AuraPreferences.self, from: encoded)
        XCTAssertEqual(decoded.emergencyRestoreHotkey, customRestore)
        XCTAssertEqual(decoded.cycleSchemeHotkey, customCycle)

        // 旧版不含快捷键字段的 JSON 应回退默认值
        let legacyJSON = Data(#"{"globalHotkeysEnabled":true}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(AuraPreferences.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.emergencyRestoreHotkey, .defaultEmergencyRestore)
        XCTAssertEqual(decodedLegacy.cycleSchemeHotkey, .defaultCycleScheme)

        // 交叉损坏 JSON：紧急恢复设为 ⌘⌥⇧S，循环切换设为非法裸键 R -> 回退后冲突 -> 双条同步回退默认
        let crossCorruptedJSON = Data(#"""
        {
          "emergencyRestoreHotkey": { "keyCode": 1, "carbonModifiers": 2816 },
          "cycleSchemeHotkey": { "keyCode": 15, "carbonModifiers": 0 }
        }
        """#.utf8)
        let decodedSanitized = try JSONDecoder().decode(AuraPreferences.self, from: crossCorruptedJSON)
        XCTAssertEqual(decodedSanitized.emergencyRestoreHotkey, .defaultEmergencyRestore)
        XCTAssertEqual(decodedSanitized.cycleSchemeHotkey, .defaultCycleScheme)
    }
}
