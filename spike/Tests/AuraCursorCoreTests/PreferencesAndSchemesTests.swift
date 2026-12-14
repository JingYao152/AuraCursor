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

    func testSavedSchemeHotkeyCompatibilityUpsertPreservationAndSanitization() throws {
        let hotkey1 = GlobalHotkeyShortcut(
            keyCode: 18, // 1
            carbonModifiers: GlobalHotkeyShortcut.cmdFlag | GlobalHotkeyShortcut.optionFlag
        )
        let hotkey2 = GlobalHotkeyShortcut(
            keyCode: 19, // 2
            carbonModifiers: GlobalHotkeyShortcut.cmdFlag | GlobalHotkeyShortcut.optionFlag
        )

        // 1. 旧版不含 hotkey 的 schemes.json 向后兼容
        let legacyID = UUID()
        let legacyJSON = Data("""
        [
          {
            "id": "\(legacyID.uuidString)",
            "name": "旧方案",
            "roleEntries": {},
            "createdAt": 0,
            "updatedAt": 0
          }
        ]
        """.utf8)
        let decodedLegacy = try JSONDecoder().decode([SavedCursorScheme].self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.count, 1)
        XCTAssertNil(decodedLegacy[0].hotkey)

        // 2. 非法 hotkey 解码自动清洗为 nil
        let invalidHotkeyJSON = Data("""
        [
          {
            "id": "\(UUID().uuidString)",
            "name": "非法热键方案",
            "roleEntries": {},
            "hotkey": { "keyCode": 15, "carbonModifiers": 0 },
            "createdAt": 0,
            "updatedAt": 0
          }
        ]
        """.utf8)
        let decodedInvalid = try JSONDecoder().decode([SavedCursorScheme].self, from: invalidHotkeyJSON)
        XCTAssertNil(decodedInvalid[0].hotkey)

        // 3. upsert 同名覆盖时保留原 id 与 hotkey
        let original = SavedCursorScheme(
            id: UUID(),
            name: "工作流",
            roleEntries: [CursorRole.arrow.rawValue: UUID()],
            hotkey: hotkey1
        )
        let newArrowID = UUID()
        let overwriteByName = SavedCursorScheme(
            name: "  工作流 ",
            roleEntries: [CursorRole.arrow.rawValue: newArrowID]
        )
        let upserted = SavedSchemeStore.upsert(overwriteByName, in: [original])
        XCTAssertEqual(upserted.count, 1)
        XCTAssertEqual(upserted[0].id, original.id)
        XCTAssertEqual(upserted[0].hotkey, hotkey1)
        XCTAssertEqual(upserted[0].roleEntries[CursorRole.arrow.rawValue], newArrowID)

        // 4. sanitizeHotkeys 清洗与系统热键冲突及跨方案重复
        let schemeA = SavedCursorScheme(name: "A", roleEntries: [:], hotkey: hotkey1)
        let schemeB = SavedCursorScheme(name: "B", roleEntries: [:], hotkey: hotkey1) // 与 A 重复
        let schemeC = SavedCursorScheme(name: "C", roleEntries: [:], hotkey: .defaultEmergencyRestore) // 与系统热键冲突
        let schemeD = SavedCursorScheme(name: "D", roleEntries: [:], hotkey: hotkey2)

        let sanitized = SavedSchemeStore.sanitizeHotkeys(
            in: [schemeA, schemeB, schemeC, schemeD],
            reservedShortcuts: [.defaultEmergencyRestore, .defaultCycleScheme]
        )
        XCTAssertTrue(sanitized.changed)
        XCTAssertEqual(sanitized.schemes[0].hotkey, hotkey1)
        XCTAssertNil(sanitized.schemes[1].hotkey)
        XCTAssertNil(sanitized.schemes[2].hotkey)
        XCTAssertEqual(sanitized.schemes[3].hotkey, hotkey2)

        // 5. validate(against: [GlobalHotkeyShortcut]) 集合查重
        if case .failure(let err) = hotkey1.validate(against: [hotkey2, hotkey1]) {
            XCTAssertEqual(err, .duplicateBinding)
        } else {
            XCTFail("应拦截集合中的重复快捷键")
        }
    }

    func testAuraLanguageResolutionAndMenuLabels() {
        XCTAssertEqual(AuraLanguage.system.rawValue, "system")
        XCTAssertEqual(AuraLanguage.zhHans.rawValue, "zh-Hans")
        XCTAssertEqual(AuraLanguage.en.rawValue, "en")

        XCTAssertEqual(AuraLanguage.system.menuDisplayName, "跟随系统 (System)")
        XCTAssertEqual(AuraLanguage.zhHans.menuDisplayName, "简体中文")
        XCTAssertEqual(AuraLanguage.en.menuDisplayName, "English")

        XCTAssertEqual(ResolvedAuraLanguage.zhHans.lprojName, "zh-Hans")
        XCTAssertEqual(ResolvedAuraLanguage.en.lprojName, "en")
        XCTAssertEqual(ResolvedAuraLanguage.zhHans.locale.identifier, "zh-Hans")
        XCTAssertEqual(ResolvedAuraLanguage.en.locale.identifier, "en")

        // 显式选择不受系统首选语言列表影响
        XCTAssertEqual(AuraLanguage.zhHans.resolved(preferredLanguages: ["en-US"]), .zhHans)
        XCTAssertEqual(AuraLanguage.en.resolved(preferredLanguages: ["zh-Hans-CN"]), .en)

        // 跟随系统：按序匹配主语言子标签，不因地区码 -CN 误判 en-CN
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["zh-Hans-CN", "en-US"]), .zhHans)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["zh-Hant-TW"]), .zhHans)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["zh_CN"]), .zhHans)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["ZH-Hans"]), .zhHans)

        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["en-CN", "zh-Hans-CN"]), .en)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["en_CN"]), .en)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["en@rg=cnzzzz", "zh-Hans-CN"]), .en)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["en-US"]), .en)

        // 顺位跳过未支持语言与畸形前导分隔符标签，若全部未命中则回退 .en
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["zh-Hans@calendar=gregorian"]), .zhHans)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["ja-JP", "zh-Hans-CN"]), .zhHans)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["ja-JP", "en-GB", "zh-Hans-CN"]), .en)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["-zh", "_en", "@zh", "zh-Hans-CN"]), .zhHans)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["-zh"]), .en)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["_en", "zh-Hans"]), .zhHans)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["enb-US", "zh-Hans"]), .zhHans)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["ja-JP"]), .en)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["fr-FR", "de-DE"]), .en)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: ["", "   "]), .en)
        XCTAssertEqual(AuraLanguage.system.resolved(preferredLanguages: []), .en)
    }

    func testPreferencesAppLanguagePersistenceAndLegacyCompatibility() throws {
        XCTAssertEqual(AuraPreferences.default.appLanguage, .system)

        // 往返序列化
        for lang in AuraLanguage.allCases {
            let prefs = AuraPreferences(appLanguage: lang)
            let data = try JSONEncoder().encode(prefs)
            let decoded = try JSONDecoder().decode(AuraPreferences.self, from: data)
            XCTAssertEqual(decoded.appLanguage, lang)
        }

        // 旧版 JSON 缺失 appLanguage 字段 -> 回退 .system
        let legacyJSON = Data(#"{"autoApplyOnDrop":true,"libraryFilter":"applicable","libraryViewMode":"flat"}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(AuraPreferences.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.appLanguage, .system)
        XCTAssertTrue(decodedLegacy.autoApplyOnDrop)
        XCTAssertEqual(decodedLegacy.libraryViewMode, .flat)
        XCTAssertEqual(decodedLegacy.libraryFilter, .applicable)

        // 未知/损坏 appLanguage 值 -> 安全回退 .system，不影响其他偏好
        let unknownLanguageJSON = Data(#"{"appLanguage":"ja-JP","autoApplyOnDrop":true}"#.utf8)
        let decodedUnknown = try JSONDecoder().decode(AuraPreferences.self, from: unknownLanguageJSON)
        XCTAssertEqual(decodedUnknown.appLanguage, .system)
        XCTAssertTrue(decodedUnknown.autoApplyOnDrop)
    }

    func testCorePreferencesBilingualCopy() throws {
        let allValidationErrors: [GlobalHotkeyValidationError] = [
            .modifierOnlyKey,
            .reservedEscapeKey,
            .unsupportedKey,
            .missingRequiredModifier,
            .reservedSystemShortcut("⌘Q"),
            .duplicateBinding,
        ]

        func containsCJK(_ text: String) -> Bool {
            text.unicodeScalars.contains { scalar in
                (0x4E00...0x9FFF).contains(scalar.value)
                    || (0x3400...0x4DBF).contains(scalar.value)
                    || (0x3000...0x303F).contains(scalar.value)
                    || (0xFF00...0xFFEF).contains(scalar.value)
            }
        }

        // 简体中文校验
        AuraLocalizationContext.withLanguage(.zhHans) {
            XCTAssertEqual(LibraryViewMode.flat.displayName, "全部列表")
            XCTAssertEqual(LibraryViewMode.groupedByPack.displayName, "按包分组")
            XCTAssertEqual(LibraryFilterMode.all.displayName, "全部")
            XCTAssertEqual(LibraryFilterMode.applicable.displayName, "可应用")
            XCTAssertEqual(LibraryFilterMode.needsCalibration.displayName, "需校准")
            XCTAssertEqual(GlobalHotkeyAction.emergencyRestore.displayName, "紧急恢复系统默认光标")
            XCTAssertEqual(GlobalHotkeyAction.cycleScheme.displayName, "循环切换已保存方案")
            XCTAssertTrue(GlobalHotkeyAction.emergencyRestore.subtitle.contains("系统默认光标"))
            XCTAssertTrue(GlobalHotkeyAction.cycleScheme.subtitle.contains("光标方案"))
            for error in allValidationErrors {
                let desc = error.errorDescription ?? ""
                XCTAssertFalse(desc.isEmpty)
                XCTAssertTrue(containsCJK(desc), "简体中文模式下错误文案应包含中文: \(desc)")
            }
            XCTAssertTrue(GlobalHotkeyValidationError.reservedSystemShortcut("⌘Q").errorDescription?.contains("⌘Q") == true)
            XCTAssertEqual(SavedCursorScheme(name: "   ", roleEntries: [:]).name, "未命名方案")
        }

        // 英文校验（全部 15+ 处均应输出无 CJK 字符或中文标点残留的自然英文）
        try AuraLocalizationContext.withLanguage(.en) {
            let englishStrings: [String] = [
                LibraryViewMode.flat.displayName,
                LibraryViewMode.groupedByPack.displayName,
                LibraryFilterMode.all.displayName,
                LibraryFilterMode.applicable.displayName,
                LibraryFilterMode.needsCalibration.displayName,
                GlobalHotkeyAction.emergencyRestore.displayName,
                GlobalHotkeyAction.cycleScheme.displayName,
                GlobalHotkeyAction.emergencyRestore.subtitle,
                GlobalHotkeyAction.cycleScheme.subtitle,
            ] + allValidationErrors.map { $0.errorDescription ?? "" }

            for text in englishStrings {
                XCTAssertFalse(text.isEmpty)
                XCTAssertFalse(containsCJK(text), "英文模式下不应残留中文字符: \(text)")
            }
            XCTAssertTrue(GlobalHotkeyValidationError.reservedSystemShortcut("⌘Q").errorDescription?.contains("⌘Q") == true)
            XCTAssertEqual(SavedCursorScheme(name: "  \n ", roleEntries: [:]).name, "Untitled Scheme")

            let emptyNameJSON = Data("""
            {
              "id": "\(UUID().uuidString)",
              "name": "   ",
              "roleEntries": {},
              "createdAt": 0,
              "updatedAt": 0
            }
            """.utf8)
            let decodedEmpty = try JSONDecoder().decode(SavedCursorScheme.self, from: emptyNameJSON)
            XCTAssertEqual(decodedEmpty.name, "Untitled Scheme")
        }
    }

    func testLocalizationContextThreadIsolationNestingAndErrorRestore() {
        let originalProcessLanguage = AuraLocalizationContext.processLanguage
        defer { AuraLocalizationContext.setProcessLanguage(originalProcessLanguage) }

        // 验证进程级语言真实切换（覆盖非默认值 .en，避免假阳性盲区）
        AuraLocalizationContext.setProcessLanguage(.en)
        XCTAssertEqual(AuraLocalizationContext.processLanguage, .en)
        XCTAssertEqual(AuraLocalizationContext.currentLanguage, .en)
        XCTAssertEqual(LibraryFilterMode.all.displayName, "All")

        AuraLocalizationContext.setProcessLanguage(.zhHans)
        XCTAssertEqual(AuraLocalizationContext.processLanguage, .zhHans)
        XCTAssertEqual(AuraLocalizationContext.currentLanguage, .zhHans)

        // 嵌套覆盖与精确还原，且闭包内允许调用 setProcessLanguage（证明不持锁执行闭包，无死锁；退出后透出新进程语言）
        AuraLocalizationContext.withLanguage(.zhHans) {
            XCTAssertEqual(AuraLocalizationContext.currentLanguage, .zhHans)
            AuraLocalizationContext.setProcessLanguage(.en)
            XCTAssertEqual(AuraLocalizationContext.processLanguage, .en)
            XCTAssertEqual(AuraLocalizationContext.currentLanguage, .zhHans)

            AuraLocalizationContext.withLanguage(.en) {
                XCTAssertEqual(AuraLocalizationContext.currentLanguage, .en)
            }
            XCTAssertEqual(AuraLocalizationContext.currentLanguage, .zhHans)
        }
        XCTAssertEqual(AuraLocalizationContext.currentLanguage, .en)

        AuraLocalizationContext.setProcessLanguage(.zhHans)
        XCTAssertEqual(AuraLocalizationContext.currentLanguage, .zhHans)

        // 抛出异常后 defer 仍精确恢复原覆盖
        struct SampleError: Error {}
        AuraLocalizationContext.withLanguage(.zhHans) {
            do {
                try AuraLocalizationContext.withLanguage(.en) {
                    XCTAssertEqual(AuraLocalizationContext.currentLanguage, .en)
                    throw SampleError()
                }
                XCTFail("应抛出 SampleError")
            } catch is SampleError {
                // expected
            } catch {
                XCTFail("意外错误类型: \(error)")
            }
            XCTAssertEqual(AuraLocalizationContext.currentLanguage, .zhHans)
        }
        XCTAssertEqual(AuraLocalizationContext.currentLanguage, .zhHans)

        // 多线程并发局部语言隔离互不污染
        let iterations = 40
        let failureLock = NSLock()
        var mismatches: [String] = []
        DispatchQueue.concurrentPerform(iterations: iterations) { index in
            let expected: ResolvedAuraLanguage = (index % 2 == 0) ? .en : .zhHans
            AuraLocalizationContext.withLanguage(expected) {
                for _ in 0..<20 {
                    let current = AuraLocalizationContext.currentLanguage
                    let label = LibraryFilterMode.all.displayName
                    let expectedLabel = (expected == .en) ? "All" : "全部"
                    if current != expected || label != expectedLabel {
                        failureLock.lock()
                        mismatches.append("iter=\(index) expected=\(expected) got=\(current) label=\(label)")
                        failureLock.unlock()
                    }
                }
            }
            if AuraLocalizationContext.currentLanguage != .zhHans {
                failureLock.lock()
                mismatches.append("iter=\(index) leaked override after exit: \(AuraLocalizationContext.currentLanguage)")
                failureLock.unlock()
            }
        }
        XCTAssertTrue(mismatches.isEmpty, "并发局部语言隔离失败: \(mismatches.prefix(5))")
        XCTAssertEqual(AuraLocalizationContext.processLanguage, .zhHans)
    }

    func testAuraReleaseInfoOfflineTagFormattingURLAndVersionComparison() throws {
        XCTAssertEqual(AuraReleaseInfo.githubReleasesURL.scheme, "https")
        XCTAssertEqual(AuraReleaseInfo.githubReleasesURL.host, "github.com")
        XCTAssertEqual(AuraReleaseInfo.githubReleasesURL.path, "/JingYao152/AuraCursor/releases")

        XCTAssertEqual(AuraReleaseInfo.releaseTag(shortVersion: "0.2", buildNumber: "2"), "v0.2-b2")
        XCTAssertEqual(AuraReleaseInfo.releaseTag(shortVersion: "v0.2", buildNumber: "1"), "v0.2-b1")
        XCTAssertEqual(AuraReleaseInfo.releaseTag(shortVersion: "0.2-b3", buildNumber: "9"), "v0.2-b3")
        XCTAssertEqual(AuraReleaseInfo.releaseTag(shortVersion: nil, buildNumber: nil), "v0.2-b1")
        XCTAssertEqual(AuraReleaseInfo.releaseTag(shortVersion: "  ", buildNumber: "0"), "v0.2-b1")

        let v01b2 = try XCTUnwrap(AuraReleaseInfo.parseTag("v0.1-b2"))
        let v02b1 = try XCTUnwrap(AuraReleaseInfo.parseTag("v0.2-b1"))
        let v02b2 = try XCTUnwrap(AuraReleaseInfo.parseTag("0.2-b2"))
        let v02Final = try XCTUnwrap(AuraReleaseInfo.parseTag("v0.2"))
        let v020Final = try XCTUnwrap(AuraReleaseInfo.parseTag("v0.2.0"))
        let v03b1 = try XCTUnwrap(AuraReleaseInfo.parseTag("v0.3-b1"))
        let v10 = try XCTUnwrap(AuraReleaseInfo.parseTag("v1.0"))

        XCTAssertEqual(v02Final, v020Final)
        XCTAssertLessThan(v01b2, v02b1)
        XCTAssertLessThan(v02b1, v02b2)
        XCTAssertLessThan(v02b2, v02Final)
        XCTAssertLessThan(v02Final, v03b1)
        XCTAssertLessThan(v03b1, v10)

        XCTAssertNil(AuraReleaseInfo.parseTag(""))
        XCTAssertNil(AuraReleaseInfo.parseTag("v0.2-rc1"))
        XCTAssertNil(AuraReleaseInfo.parseTag("v0.2-b0"))
        XCTAssertNil(AuraReleaseInfo.parseTag("v0..2"))
    }
}
