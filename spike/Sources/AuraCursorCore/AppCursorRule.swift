import Foundation

public enum AppRuleActionMode: String, Codable, Equatable, Sendable, CaseIterable {
    case fallbackToSystem
    case applyEntry
    case applyPack
    case applyScheme

    public var displayName: String {
        switch self {
        case .fallbackToSystem:
            return AuraLocalizationContext.localized(zhHans: "自动回退系统默认", en: "Fallback to System Default")
        case .applyEntry:
            return AuraLocalizationContext.localized(zhHans: "切换为指定光标", en: "Switch to Specific Cursor")
        case .applyPack:
            return AuraLocalizationContext.localized(zhHans: "切换为指定指针包", en: "Switch to Specific Pack")
        case .applyScheme:
            return AuraLocalizationContext.localized(zhHans: "切换为已保存方案", en: "Switch to Saved Scheme")
        }
    }
}

public struct AppCursorRule: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var bundleIdentifier: String
    public var appName: String
    public var mode: AppRuleActionMode
    public var targetEntryID: UUID?
    public var targetPackID: UUID?
    public var targetSchemeID: UUID?
    public var targetLabel: String?
    public var isEnabled: Bool
    public var createdAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case bundleIdentifier
        case appName
        case mode
        case targetEntryID
        case targetPackID
        case targetSchemeID
        case targetLabel
        case isEnabled
        case createdAt
    }

    public init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        appName: String,
        mode: AppRuleActionMode = .fallbackToSystem,
        targetEntryID: UUID? = nil,
        targetPackID: UUID? = nil,
        targetSchemeID: UUID? = nil,
        targetLabel: String? = nil,
        isEnabled: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.bundleIdentifier = AppCursorRuleEngine.normalizeBundleID(bundleIdentifier)
        self.appName = appName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? bundleIdentifier
            : appName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.mode = mode
        self.targetEntryID = targetEntryID
        self.targetPackID = targetPackID
        self.targetSchemeID = targetSchemeID
        self.targetLabel = targetLabel
        self.isEnabled = isEnabled
        self.createdAt = createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(UUID.self, forKey: .id)
        let bundleIdentifier = try container.decode(String.self, forKey: .bundleIdentifier)
        let appName = try container.decode(String.self, forKey: .appName)
        let mode = try container.decodeIfPresent(AppRuleActionMode.self, forKey: .mode) ?? .fallbackToSystem
        let targetEntryID = try container.decodeIfPresent(UUID.self, forKey: .targetEntryID)
        let targetPackID = try container.decodeIfPresent(UUID.self, forKey: .targetPackID)
        let targetSchemeID = try container.decodeIfPresent(UUID.self, forKey: .targetSchemeID)
        let targetLabel = try container.decodeIfPresent(String.self, forKey: .targetLabel)
        let isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        let createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.init(
            id: id,
            bundleIdentifier: bundleIdentifier,
            appName: appName,
            mode: mode,
            targetEntryID: targetEntryID,
            targetPackID: targetPackID,
            targetSchemeID: targetSchemeID,
            targetLabel: targetLabel,
            isEnabled: isEnabled,
            createdAt: createdAt
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(bundleIdentifier, forKey: .bundleIdentifier)
        try container.encode(appName, forKey: .appName)
        try container.encode(mode, forKey: .mode)
        try container.encodeIfPresent(targetEntryID, forKey: .targetEntryID)
        try container.encodeIfPresent(targetPackID, forKey: .targetPackID)
        try container.encodeIfPresent(targetSchemeID, forKey: .targetSchemeID)
        try container.encodeIfPresent(targetLabel, forKey: .targetLabel)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(createdAt, forKey: .createdAt)
    }

    public var actionSummary: String {
        switch mode {
        case .fallbackToSystem:
            return AuraLocalizationContext.localized(
                zhHans: "自动回退系统默认",
                en: "Fallback to System Default"
            )
        case .applyEntry:
            if let label = targetLabel, !label.isEmpty {
                return AuraLocalizationContext.localized(
                    zhHans: "切换光标：\(label)",
                    en: "Switch Cursor: \(label)"
                )
            }
            return AuraLocalizationContext.localized(
                zhHans: "切换为指定光标（未指定）",
                en: "Switch to Specific Cursor (Unassigned)"
            )
        case .applyPack:
            if let label = targetLabel, !label.isEmpty {
                return AuraLocalizationContext.localized(
                    zhHans: "切换指针包：\(label)",
                    en: "Switch Pack: \(label)"
                )
            }
            return AuraLocalizationContext.localized(
                zhHans: "切换为指定指针包（未指定）",
                en: "Switch to Specific Pack (Unassigned)"
            )
        case .applyScheme:
            if let label = targetLabel, !label.isEmpty {
                return AuraLocalizationContext.localized(
                    zhHans: "切换方案：\(label)",
                    en: "Switch Scheme: \(label)"
                )
            }
            return AuraLocalizationContext.localized(
                zhHans: "切换为已保存方案（未指定）",
                en: "Switch to Saved Scheme (Unassigned)"
            )
        }
    }
}

public struct AppCursorRuleConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var rules: [AppCursorRule]

    public init(isEnabled: Bool = true, rules: [AppCursorRule] = []) {
        self.isEnabled = isEnabled
        self.rules = rules
    }

    public static let `default` = AppCursorRuleConfig(isEnabled: true, rules: [])
}

public struct AppCursorRulePreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let bundleIdentifier: String
    public let appName: String
    public let category: String
    public let defaultMode: AppRuleActionMode

    public init(
        bundleIdentifier: String,
        appName: String,
        category: String,
        defaultMode: AppRuleActionMode = .fallbackToSystem
    ) {
        self.id = AppCursorRuleEngine.normalizeBundleID(bundleIdentifier)
        self.bundleIdentifier = self.id
        self.appName = appName
        self.category = category
        self.defaultMode = defaultMode
    }

    public static var recommended: [AppCursorRulePreset] {
        [
            AppCursorRulePreset(
                bundleIdentifier: "com.microsoft.rdc.macos",
                appName: "Windows App / Remote Desktop",
                category: AuraLocalizationContext.localized(zhHans: "远程桌面", en: "Remote Desktop")
            ),
            AppCursorRulePreset(
                bundleIdentifier: "com.parallels.desktop.console",
                appName: "Parallels Desktop",
                category: AuraLocalizationContext.localized(zhHans: "虚拟机", en: "Virtual Machine")
            ),
            AppCursorRulePreset(
                bundleIdentifier: "com.vmware.fusion",
                appName: "VMware Fusion",
                category: AuraLocalizationContext.localized(zhHans: "虚拟机", en: "Virtual Machine")
            ),
            AppCursorRulePreset(
                bundleIdentifier: "com.figma.Desktop",
                appName: "Figma",
                category: AuraLocalizationContext.localized(zhHans: "设计软件", en: "Design Tool")
            ),
            AppCursorRulePreset(
                bundleIdentifier: "org.blenderfoundation.blender",
                appName: "Blender",
                category: AuraLocalizationContext.localized(zhHans: "3D 设计", en: "3D Design")
            )
        ]
    }
}

public enum AppCursorRuleEngine {
    public static func normalizeBundleID(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// 评估当前前台应用是否命中某条已启用规则。
    /// - 当全局开关关闭、前台 Bundle ID 为空、或前台应用为 AuraCursor 自身时，返回 nil。
    public static func matchingRule(
        for frontmostBundleID: String?,
        selfBundleID: String?,
        config: AppCursorRuleConfig
    ) -> AppCursorRule? {
        guard config.isEnabled, let rawFrontmost = frontmostBundleID else {
            return nil
        }
        let normalizedFrontmost = normalizeBundleID(rawFrontmost)
        guard !normalizedFrontmost.isEmpty else {
            return nil
        }
        if let rawSelf = selfBundleID {
            let normalizedSelf = normalizeBundleID(rawSelf)
            if !normalizedSelf.isEmpty && normalizedFrontmost == normalizedSelf {
                return nil
            }
        }
        return config.rules.first { rule in
            rule.isEnabled && normalizeBundleID(rule.bundleIdentifier) == normalizedFrontmost
        }
    }

    /// 将规则按归一化 Bundle ID 去重追加或更新
    public static func upsert(_ rule: AppCursorRule, in rules: [AppCursorRule]) -> [AppCursorRule] {
        var updated = rules
        let key = normalizeBundleID(rule.bundleIdentifier)
        if let index = updated.firstIndex(where: { $0.id == rule.id || normalizeBundleID($0.bundleIdentifier) == key }) {
            updated[index] = rule
        } else {
            updated.append(rule)
        }
        return updated
    }

    /// 检查规则引用的目标条目、指针包或已保存方案是否已从本地库中移除
    public static func isTargetMissing(
        rule: AppCursorRule,
        availableEntryIDs: Set<UUID>,
        availablePackIDs: Set<UUID>,
        availableSchemeIDs: Set<UUID> = []
    ) -> Bool {
        switch rule.mode {
        case .fallbackToSystem:
            return false
        case .applyEntry:
            guard let id = rule.targetEntryID else { return true }
            return !availableEntryIDs.contains(id)
        case .applyPack:
            guard let id = rule.targetPackID else { return true }
            return !availablePackIDs.contains(id)
        case .applyScheme:
            guard let id = rule.targetSchemeID else { return true }
            return !availableSchemeIDs.contains(id)
        }
    }
}

public final class AppCursorRuleStore {
    public let baseDirectory: URL
    private let fileURL: URL

    public init(baseDirectory: URL? = nil) {
        let base = baseDirectory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AuraCursor", isDirectory: true)
        self.baseDirectory = base
        self.fileURL = base.appendingPathComponent("app-rules.json", isDirectory: false)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    public func load() -> AppCursorRuleConfig {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(AppCursorRuleConfig.self, from: data) else {
            return .default
        }
        return decoded
    }

    public func save(_ config: AppCursorRuleConfig) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(config) else { return }
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    public func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
