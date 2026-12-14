import Foundation

/// 解析后的最终应用语言（对应打包后的 `.lproj` 目录名与 `Locale` 标识）。
public enum ResolvedAuraLanguage: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case zhHans = "zh-Hans"
    case en = "en"

    public var lprojName: String { rawValue }

    public var localeIdentifier: String { rawValue }

    public var locale: Locale {
        Locale(identifier: localeIdentifier)
    }

    public func localized(zhHans: String, en: String) -> String {
        switch self {
        case .zhHans:
            return zhHans
        case .en:
            return en
        }
    }
}

/// 用户可选应用语言偏好。
public enum AuraLanguage: String, Codable, Equatable, Hashable, Sendable, CaseIterable, Identifiable {
    case system
    case zhHans = "zh-Hans"
    case en = "en"

    public var id: String { rawValue }

    /// 自明菜单标签：任意当前语言下均可无歧义识别，避免误切语言后无法切回。
    public var menuDisplayName: String {
        switch self {
        case .system:
            return "跟随系统 (System)"
        case .zhHans:
            return "简体中文"
        case .en:
            return "English"
        }
    }

    /// 兼容 `displayName` 读取入口，与 `menuDisplayName` 保持一致。
    public var displayName: String {
        menuDisplayName
    }

    /// 纯函数：将用户语言偏好解析为最终生效语言。
    /// 当为 `.system` 时按序匹配 `preferredLanguages` 首个受支持主语言子标签：
    /// `zh*` → `.zhHans`，`en*` → `.en`，其余未命中或空列表回退 `.en`；
    /// 绝不依据地区子标签（如 `en-CN` 中的 `-CN`）误判语言。
    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedAuraLanguage {
        switch self {
        case .zhHans:
            return .zhHans
        case .en:
            return .en
        case .system:
            for rawTag in preferredLanguages {
                let primary = Self.primaryLanguageSubtag(from: rawTag)
                if primary == "zh" {
                    return .zhHans
                }
                if primary == "en" {
                    return .en
                }
            }
            return .en
        }
    }

    private static func primaryLanguageSubtag(from tag: String) -> String {
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return "" }
        // 关闭 omittingEmptySubsequences，确保前导分隔符畸形串（如 "-zh"、"_en"）返回空子标签而非误判为有效语言。
        return trimmed
            .split(maxSplits: 1, omittingEmptySubsequences: false, whereSeparator: { $0 == "-" || $0 == "_" || $0 == "@" || $0 == "." })
            .first
            .map(String.init) ?? ""
    }
}

/// 核心层双层线程安全本地化上下文：
/// 1. 优先读取 `Thread.current.threadDictionary` 线程局部覆盖（供测试或隔离任务使用）；
/// 2. 否则读取由 `NSLock` 保护的进程级 `_processLanguage`（默认 `.zhHans`）。
public enum AuraLocalizationContext {
    private final class ProcessLanguageBox: @unchecked Sendable {
        private let lock = NSLock()
        private var _processLanguage: ResolvedAuraLanguage = .zhHans

        var value: ResolvedAuraLanguage {
            lock.lock()
            defer { lock.unlock() }
            return _processLanguage
        }

        func set(_ language: ResolvedAuraLanguage) {
            lock.lock()
            _processLanguage = language
            lock.unlock()
        }
    }

    private static let processState = ProcessLanguageBox()
    private static let threadOverrideKey = "com.auracursor.localization.threadLanguageOverride"

    /// 当前进程级语言（不包含线程局部覆盖）。
    public static var processLanguage: ResolvedAuraLanguage {
        processState.value
    }

    /// 当前线程生效语言（线程局部覆盖优先于进程级语言）。
    public static var currentLanguage: ResolvedAuraLanguage {
        if let raw = Thread.current.threadDictionary[threadOverrideKey] as? String,
           let overrideLanguage = ResolvedAuraLanguage(rawValue: raw) {
            return overrideLanguage
        }
        return processLanguage
    }

    /// 更新进程级默认语言（仅持锁执行单次枚举赋值）。
    public static func setProcessLanguage(_ language: ResolvedAuraLanguage) {
        processState.set(language)
    }

    /// 在当前线程作用域内临时覆盖语言，退出作用域或抛出异常后通过 `defer` 精确还原。
    /// 全程仅操作当前线程字典，严禁持锁执行外部闭包。
    public static func withLanguage<T>(
        _ language: ResolvedAuraLanguage,
        operation: () throws -> T
    ) rethrows -> T {
        let dictionary = Thread.current.threadDictionary
        let previous = dictionary[threadOverrideKey]
        dictionary[threadOverrideKey] = language.rawValue
        defer {
            if let previous {
                dictionary[threadOverrideKey] = previous
            } else {
                dictionary.removeObject(forKey: threadOverrideKey)
            }
        }
        return try operation()
    }

    /// 按当前生效语言返回对应中/英文案。
    public static func localized(zhHans: String, en: String) -> String {
        currentLanguage.localized(zhHans: zhHans, en: en)
    }
}

public enum LibraryViewMode: String, Codable, Equatable, Sendable, CaseIterable {
    case flat
    case groupedByPack

    public var displayName: String {
        switch self {
        case .flat:
            return AuraLocalizationContext.localized(zhHans: "全部列表", en: "Flat List")
        case .groupedByPack:
            return AuraLocalizationContext.localized(zhHans: "按包分组", en: "Grouped by Pack")
        }
    }
}

public enum LibraryFilterMode: String, Codable, Equatable, Sendable, CaseIterable {
    case all
    case applicable
    case needsCalibration

    public var displayName: String {
        switch self {
        case .all:
            return AuraLocalizationContext.localized(zhHans: "全部", en: "All")
        case .applicable:
            return AuraLocalizationContext.localized(zhHans: "可应用", en: "Applicable")
        case .needsCalibration:
            return AuraLocalizationContext.localized(zhHans: "需校准", en: "Needs Calibration")
        }
    }
}

public enum CursorScaleBounds {
    public static let min: Float = 1.0
    public static let max: Float = 3.0
    public static let presets: [Float] = [1.0, 1.5, 2.0, 2.5, 3.0]

    public static func clamp(_ value: Float) -> Float {
        guard value.isFinite else { return min }
        return Swift.min(Swift.max(value, min), max)
    }
}

public enum GlobalHotkeyAction: String, Codable, Equatable, Sendable, CaseIterable, Identifiable {
    case emergencyRestore
    case cycleScheme

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .emergencyRestore:
            return AuraLocalizationContext.localized(
                zhHans: "紧急恢复系统默认光标",
                en: "Emergency Restore System Cursors"
            )
        case .cycleScheme:
            return AuraLocalizationContext.localized(
                zhHans: "循环切换已保存方案",
                en: "Cycle Saved Schemes"
            )
        }
    }

    public var subtitle: String {
        switch self {
        case .emergencyRestore:
            return AuraLocalizationContext.localized(
                zhHans: "任意前台应用下立即还原全部系统默认光标",
                en: "Immediately restore all default macOS cursors from any app"
            )
        case .cycleScheme:
            return AuraLocalizationContext.localized(
                zhHans: "按顺序切换下一套已保存的光标方案",
                en: "Switch to the next saved cursor scheme in order"
            )
        }
    }

    public var defaultShortcut: GlobalHotkeyShortcut {
        switch self {
        case .emergencyRestore:
            return .defaultEmergencyRestore
        case .cycleScheme:
            return .defaultCycleScheme
        }
    }
}

public enum GlobalHotkeyValidationError: Error, Equatable, Sendable, LocalizedError {
    case modifierOnlyKey
    case reservedEscapeKey
    case unsupportedKey
    case missingRequiredModifier
    case reservedSystemShortcut(String)
    case duplicateBinding

    public var errorDescription: String? {
        switch self {
        case .modifierOnlyKey:
            return AuraLocalizationContext.localized(
                zhHans: "不能仅使用修饰键，请再按一个主键。",
                en: "Modifier keys alone cannot be used. Press a primary key as well."
            )
        case .reservedEscapeKey:
            return AuraLocalizationContext.localized(
                zhHans: "Esc 保留用于取消录制，请选择其他按键。",
                en: "Esc is reserved to cancel recording. Choose another key."
            )
        case .unsupportedKey:
            return AuraLocalizationContext.localized(
                zhHans: "暂不支持该按键，请改用字母、数字、方向键、常用符号或 F1–F19。",
                en: "This key is not supported. Use a letter, number, arrow key, common symbol, or F1–F19."
            )
        case .missingRequiredModifier:
            return AuraLocalizationContext.localized(
                zhHans: "非功能键请至少搭配 ⌘、⌥ 或 ⌃ 之一，以免干扰正常输入。",
                en: "Non-function keys require at least one of ⌘, ⌥, or ⌃ to avoid interfering with normal typing."
            )
        case .reservedSystemShortcut(let label):
            return AuraLocalizationContext.localized(
                zhHans: "快捷键 \(label) 为系统高频保留组合，请改用其他组合。",
                en: "Shortcut \(label) is reserved by macOS for common system actions. Choose another combination."
            )
        case .duplicateBinding:
            return AuraLocalizationContext.localized(
                zhHans: "该快捷键已被另一条全局动作占用，请选择不同组合。",
                en: "This shortcut is already assigned to another global action. Choose a different combination."
            )
        }
    }
}

/// 纯 Foundation 的 Carbon 虚拟键码与修饰键组合模型（无外部依赖、可跨平台单测）。
public struct GlobalHotkeyShortcut: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var carbonModifiers: UInt32

    public static let cmdFlag: UInt32 = 0x0100
    public static let shiftFlag: UInt32 = 0x0200
    public static let optionFlag: UInt32 = 0x0800
    public static let controlFlag: UInt32 = 0x1000
    public static let supportedModifiersMask: UInt32 = cmdFlag | shiftFlag | optionFlag | controlFlag

    public static let escapeKeyCode: UInt32 = 53

    /// 默认紧急恢复快捷键：⌘⌥⇧R（kVK_ANSI_R = 15）
    public static let defaultEmergencyRestore = GlobalHotkeyShortcut(
        keyCode: 15,
        carbonModifiers: cmdFlag | optionFlag | shiftFlag
    )

    /// 默认循环切换方案快捷键：⌘⌥⇧S（kVK_ANSI_S = 1）
    public static let defaultCycleScheme = GlobalHotkeyShortcut(
        keyCode: 1,
        carbonModifiers: cmdFlag | optionFlag | shiftFlag
    )

    /// macOS 非连续功能键虚拟键码白名单（F1–F19）
    public static let functionKeyCodes: Set<UInt32> = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109,
        103, 111, 105, 107, 113, 106, 64, 79, 80,
    ]

    /// 纯修饰键虚拟键码集合（左右 Command/Shift/Option/Control、CapsLock、Fn）
    public static let modifierOnlyKeyCodes: Set<UInt32> = [
        54, 55, 56, 57, 58, 59, 60, 61, 62, 63,
    ]

    /// 受支持虚拟键码到可读键名的映射表
    public static let keyCodeLabels: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9",
        26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[",
        34: "I", 35: "P", 36: "Return", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";",
        42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space",
        50: "`", 51: "Delete",
        64: "F17", 79: "F18", 80: "F19",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
        103: "F11", 105: "F13", 106: "F16", 107: "F14", 109: "F10", 111: "F12", 113: "F15",
        117: "FwdDel", 118: "F4", 120: "F2", 122: "F1",
        123: "←", 124: "→", 125: "↓", 126: "↑",
    ]

    /// 系统高危或单 ⌘ 高频编辑保留组合
    private static let reservedSystemShortcuts: Set<GlobalHotkeyShortcut> = [
        // 系统级保留：⌘Q / ⌘W / ⌘H / ⌘M / ⌘, / ⌘Tab / ⌘Space / ⌘⌃Q
        GlobalHotkeyShortcut(keyCode: 12, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 13, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 4, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 46, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 43, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 48, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 49, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 12, carbonModifiers: cmdFlag | controlFlag),
        // 单 ⌘ 常用全局编辑键：⌘C / ⌘V / ⌘X / ⌘A / ⌘Z / ⌘S
        GlobalHotkeyShortcut(keyCode: 8, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 9, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 7, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 0, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 6, carbonModifiers: cmdFlag),
        GlobalHotkeyShortcut(keyCode: 1, carbonModifiers: cmdFlag),
    ]

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers & Self.supportedModifiersMask
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.keyCode = try container.decode(UInt32.self, forKey: .keyCode)
        let rawModifiers = try container.decode(UInt32.self, forKey: .carbonModifiers)
        self.carbonModifiers = rawModifiers & Self.supportedModifiersMask
    }

    public var isFunctionKey: Bool {
        Self.functionKeyCodes.contains(keyCode)
    }

    public var keyLabel: String? {
        Self.keyCodeLabels[keyCode]
    }

    /// 刻意保持 AuraCursor 既有的 `⌘⌥⇧⌃` 修饰键顺序（与历史文档/界面中的 `⌘⌥⇧R` / `⌘⌥⇧S` 一致）。
    public static func modifierSymbols(for carbonModifiers: UInt32) -> String {
        let normalized = carbonModifiers & supportedModifiersMask
        var symbols = ""
        if normalized & cmdFlag != 0 { symbols += "⌘" }
        if normalized & optionFlag != 0 { symbols += "⌥" }
        if normalized & shiftFlag != 0 { symbols += "⇧" }
        if normalized & controlFlag != 0 { symbols += "⌃" }
        return symbols
    }

    public var displayString: String {
        let mods = Self.modifierSymbols(for: carbonModifiers)
        let key = keyLabel ?? "Key(\(keyCode))"
        return mods + key
    }

    public func validate(against other: GlobalHotkeyShortcut? = nil) -> Result<Void, GlobalHotkeyValidationError> {
        validate(against: other.map { [$0] } ?? [])
    }

    public func validate(against conflicts: [GlobalHotkeyShortcut]) -> Result<Void, GlobalHotkeyValidationError> {
        if Self.modifierOnlyKeyCodes.contains(keyCode) {
            return .failure(.modifierOnlyKey)
        }
        if keyCode == Self.escapeKeyCode {
            return .failure(.reservedEscapeKey)
        }
        guard keyLabel != nil else {
            return .failure(.unsupportedKey)
        }
        let primaryModifiers = Self.cmdFlag | Self.optionFlag | Self.controlFlag
        if !isFunctionKey && (carbonModifiers & primaryModifiers) == 0 {
            return .failure(.missingRequiredModifier)
        }
        if Self.reservedSystemShortcuts.contains(self) {
            return .failure(.reservedSystemShortcut(displayString))
        }
        if conflicts.contains(self) {
            return .failure(.duplicateBinding)
        }
        return .success(())
    }
}

public struct AuraPreferences: Codable, Equatable, Sendable {
    public var autoApplyOnDrop: Bool
    public var libraryViewMode: LibraryViewMode
    public var libraryFilter: LibraryFilterMode
    public var isLeftHandedMode: Bool
    public var appearanceAutoSwitchEnabled: Bool
    public var lightSchemeID: UUID?
    public var darkSchemeID: UUID?
    public var globalHotkeysEnabled: Bool
    public var emergencyRestoreHotkey: GlobalHotkeyShortcut
    public var cycleSchemeHotkey: GlobalHotkeyShortcut
    public var appLanguage: AuraLanguage

    public init(
        autoApplyOnDrop: Bool = false,
        libraryViewMode: LibraryViewMode = .groupedByPack,
        libraryFilter: LibraryFilterMode = .all,
        isLeftHandedMode: Bool = false,
        appearanceAutoSwitchEnabled: Bool = false,
        lightSchemeID: UUID? = nil,
        darkSchemeID: UUID? = nil,
        globalHotkeysEnabled: Bool = true,
        emergencyRestoreHotkey: GlobalHotkeyShortcut = .defaultEmergencyRestore,
        cycleSchemeHotkey: GlobalHotkeyShortcut = .defaultCycleScheme,
        appLanguage: AuraLanguage = .system
    ) {
        self.autoApplyOnDrop = autoApplyOnDrop
        self.libraryViewMode = libraryViewMode
        self.libraryFilter = libraryFilter
        self.isLeftHandedMode = isLeftHandedMode
        self.appearanceAutoSwitchEnabled = appearanceAutoSwitchEnabled
        self.lightSchemeID = lightSchemeID
        self.darkSchemeID = darkSchemeID
        self.globalHotkeysEnabled = globalHotkeysEnabled
        self.emergencyRestoreHotkey = emergencyRestoreHotkey
        self.cycleSchemeHotkey = cycleSchemeHotkey
        self.appLanguage = appLanguage
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.autoApplyOnDrop = try container.decodeIfPresent(Bool.self, forKey: .autoApplyOnDrop) ?? false
        self.libraryViewMode = try container.decodeIfPresent(LibraryViewMode.self, forKey: .libraryViewMode) ?? .groupedByPack
        self.libraryFilter = try container.decodeIfPresent(LibraryFilterMode.self, forKey: .libraryFilter) ?? .all
        self.isLeftHandedMode = try container.decodeIfPresent(Bool.self, forKey: .isLeftHandedMode) ?? false
        self.appearanceAutoSwitchEnabled = try container.decodeIfPresent(Bool.self, forKey: .appearanceAutoSwitchEnabled) ?? false
        self.lightSchemeID = try container.decodeIfPresent(UUID.self, forKey: .lightSchemeID)
        self.darkSchemeID = try container.decodeIfPresent(UUID.self, forKey: .darkSchemeID)
        self.globalHotkeysEnabled = try container.decodeIfPresent(Bool.self, forKey: .globalHotkeysEnabled) ?? true
        self.appLanguage = (try? container.decodeIfPresent(AuraLanguage.self, forKey: .appLanguage)) ?? .system

        // 两阶段安全清洗：先逐条校验非法值回退默认，再检查交叉重复并双条回退
        let decodedRestore = (try? container.decodeIfPresent(GlobalHotkeyShortcut.self, forKey: .emergencyRestoreHotkey))
            ?? .defaultEmergencyRestore
        let decodedCycle = (try? container.decodeIfPresent(GlobalHotkeyShortcut.self, forKey: .cycleSchemeHotkey))
            ?? .defaultCycleScheme

        var sanitizedRestore = (try? decodedRestore.validate().get()) != nil ? decodedRestore : .defaultEmergencyRestore
        var sanitizedCycle = (try? decodedCycle.validate().get()) != nil ? decodedCycle : .defaultCycleScheme
        if sanitizedRestore == sanitizedCycle {
            sanitizedRestore = .defaultEmergencyRestore
            sanitizedCycle = .defaultCycleScheme
        }
        self.emergencyRestoreHotkey = sanitizedRestore
        self.cycleSchemeHotkey = sanitizedCycle
    }

    public static let `default` = AuraPreferences()
}

public final class AuraPreferencesStore {
    public let baseDirectory: URL
    private let fileURL: URL

    public init(baseDirectory: URL? = nil) {
        let base = baseDirectory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AuraCursor", isDirectory: true)
        self.baseDirectory = base
        self.fileURL = base.appendingPathComponent("preferences.json", isDirectory: false)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    public func load() -> AuraPreferences {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(AuraPreferences.self, from: data) else {
            return .default
        }
        return decoded
    }

    public func save(_ preferences: AuraPreferences) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(preferences) else { return }
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    public func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

public struct SavedCursorScheme: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    /// key: CursorRole.rawValue, value: LibraryEntry.id
    public var roleEntries: [String: UUID]
    public var hotkey: GlobalHotkeyShortcut?
    public let createdAt: Date
    public var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case roleEntries
        case hotkey
        case createdAt
        case updatedAt
    }

    private static var untitledSchemeName: String {
        AuraLocalizationContext.localized(zhHans: "未命名方案", en: "Untitled Scheme")
    }

    public init(
        id: UUID = UUID(),
        name: String,
        roleEntries: [String: UUID],
        hotkey: GlobalHotkeyShortcut? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.name = trimmed.isEmpty ? Self.untitledSchemeName : trimmed
        self.roleEntries = roleEntries
        if let hotkey, (try? hotkey.validate().get()) != nil {
            self.hotkey = hotkey
        } else {
            self.hotkey = nil
        }
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        let rawName = try container.decode(String.self, forKey: .name)
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = trimmed.isEmpty ? Self.untitledSchemeName : trimmed
        self.roleEntries = try container.decode([String: UUID].self, forKey: .roleEntries)
        if let decodedHotkey = try container.decodeIfPresent(GlobalHotkeyShortcut.self, forKey: .hotkey),
           (try? decodedHotkey.validate().get()) != nil {
            self.hotkey = decodedHotkey
        } else {
            self.hotkey = nil
        }
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }

    public var roleCount: Int {
        roleEntries.count
    }

    public func resolvedMap() -> [CursorRole: UUID] {
        var result: [CursorRole: UUID] = [:]
        for (raw, id) in roleEntries {
            if let role = CursorRole(rawValue: raw), role.isSystemApplicable {
                result[role] = id
            }
        }
        return result
    }
}

public final class SavedSchemeStore {
    public let baseDirectory: URL
    private let fileURL: URL

    public init(baseDirectory: URL? = nil) {
        let base = baseDirectory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AuraCursor", isDirectory: true)
        self.baseDirectory = base
        self.fileURL = base.appendingPathComponent("schemes.json", isDirectory: false)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    public func load() -> [SavedCursorScheme] {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([SavedCursorScheme].self, from: data) else {
            return []
        }
        return decoded
    }

    public func save(_ schemes: [SavedCursorScheme]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(schemes) else { return }
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    public static func upsert(_ scheme: SavedCursorScheme, in schemes: [SavedCursorScheme]) -> [SavedCursorScheme] {
        var updated = schemes
        if let idx = updated.firstIndex(where: { $0.id == scheme.id || $0.name.caseInsensitiveCompare(scheme.name) == .orderedSame }) {
            let existing = updated[idx]
            updated[idx] = SavedCursorScheme(
                id: existing.id,
                name: scheme.name,
                roleEntries: scheme.roleEntries,
                hotkey: scheme.hotkey ?? existing.hotkey,
                createdAt: existing.createdAt,
                updatedAt: scheme.updatedAt
            )
        } else {
            updated.append(scheme)
        }
        return updated
    }

    public static func sanitizeHotkeys(
        in schemes: [SavedCursorScheme],
        reservedShortcuts: [GlobalHotkeyShortcut]
    ) -> (schemes: [SavedCursorScheme], changed: Bool) {
        var result: [SavedCursorScheme] = []
        result.reserveCapacity(schemes.count)
        var seenShortcuts: [GlobalHotkeyShortcut] = []
        var changed = false

        for var scheme in schemes {
            if let shortcut = scheme.hotkey {
                if case .success = shortcut.validate(against: reservedShortcuts + seenShortcuts) {
                    seenShortcuts.append(shortcut)
                } else {
                    scheme.hotkey = nil
                    changed = true
                }
            }
            result.append(scheme)
        }
        return (result, changed)
    }

    public func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

public struct AuraReleaseVersion: Comparable, Equatable, Sendable {
    public let components: [Int]
    /// `nil` 表示正式版（同主次版本号下排序高于任意 `-bN` 预发布构建）
    public let betaNumber: Int?

    public init(components: [Int], betaNumber: Int? = nil) {
        var normalized = components
        while normalized.count > 1, normalized.last == 0 {
            normalized.removeLast()
        }
        self.components = normalized.isEmpty ? [0] : normalized
        self.betaNumber = betaNumber
    }

    public static func < (lhs: AuraReleaseVersion, rhs: AuraReleaseVersion) -> Bool {
        let maxCount = max(lhs.components.count, rhs.components.count)
        for idx in 0..<maxCount {
            let leftVal = idx < lhs.components.count ? lhs.components[idx] : 0
            let rightVal = idx < rhs.components.count ? rhs.components[idx] : 0
            if leftVal != rightVal {
                return leftVal < rightVal
            }
        }
        switch (lhs.betaNumber, rhs.betaNumber) {
        case (nil, nil):
            return false
        case (.some, nil):
            return true
        case (nil, .some):
            return false
        case let (.some(lb), .some(rb)):
            return lb < rb
        }
    }
}

/// 离线优先版本元数据与手动 GitHub Releases 检查辅助（零网络请求，仅格式化本地构建版本并提供静态官方发布页地址）。
public enum AuraReleaseInfo {
    public static let githubReleasesURLString = "https://github.com/JingYao152/AuraCursor/releases"
    public static let githubReleasesURL = URL(string: githubReleasesURLString)!

    public static func releaseTag(shortVersion: String?, buildNumber: String?) -> String {
        let trimmedShort = (shortVersion ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let strippedShort: String
        if trimmedShort.isEmpty {
            strippedShort = "0.2"
        } else if trimmedShort.hasPrefix("v") || trimmedShort.hasPrefix("V") {
            let dropped = String(trimmedShort.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            strippedShort = dropped.isEmpty ? "0.2" : dropped
        } else {
            strippedShort = trimmedShort
        }

        if strippedShort.range(of: #"-b\d+$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return "v\(strippedShort)"
        }

        let trimmedBuild = (buildNumber ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBuild = Int(trimmedBuild).flatMap { $0 > 0 ? String($0) : nil } ?? "1"
        return "v\(strippedShort)-b\(resolvedBuild)"
    }

    public static func parseTag(_ rawTag: String) -> AuraReleaseVersion? {
        var text = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("v") || text.hasPrefix("V") {
            text.removeFirst()
        }
        var beta: Int? = nil
        let parts = text.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let versionPart = String(parts[0])
        if parts.count == 2 {
            let suffix = parts[1].lowercased()
            guard suffix.hasPrefix("b"),
                  let betaVal = Int(suffix.dropFirst()),
                  betaVal > 0 else {
                return nil
            }
            beta = betaVal
        }
        let rawNums = versionPart.split(separator: ".", omittingEmptySubsequences: false)
        guard !rawNums.isEmpty else { return nil }
        var nums: [Int] = []
        nums.reserveCapacity(rawNums.count)
        for token in rawNums {
            guard !token.isEmpty, let val = Int(token), val >= 0 else { return nil }
            nums.append(val)
        }
        return AuraReleaseVersion(components: nums, betaNumber: beta)
    }
}
