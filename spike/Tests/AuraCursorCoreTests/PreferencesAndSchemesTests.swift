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
}
