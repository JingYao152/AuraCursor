import Foundation

public enum LibraryViewMode: String, Codable, Equatable, Sendable, CaseIterable {
    case flat
    case groupedByPack

    public var displayName: String {
        switch self {
        case .flat: return "全部列表"
        case .groupedByPack: return "按包分组"
        }
    }
}

public enum LibraryFilterMode: String, Codable, Equatable, Sendable, CaseIterable {
    case all
    case applicable
    case needsCalibration

    public var displayName: String {
        switch self {
        case .all: return "全部"
        case .applicable: return "可应用"
        case .needsCalibration: return "需校准"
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

public struct AuraPreferences: Codable, Equatable, Sendable {
    public var autoApplyOnDrop: Bool
    public var libraryViewMode: LibraryViewMode
    public var libraryFilter: LibraryFilterMode
    public var isLeftHandedMode: Bool
    public var appearanceAutoSwitchEnabled: Bool
    public var lightSchemeID: UUID?
    public var darkSchemeID: UUID?
    public var globalHotkeysEnabled: Bool

    public init(
        autoApplyOnDrop: Bool = false,
        libraryViewMode: LibraryViewMode = .groupedByPack,
        libraryFilter: LibraryFilterMode = .all,
        isLeftHandedMode: Bool = false,
        appearanceAutoSwitchEnabled: Bool = false,
        lightSchemeID: UUID? = nil,
        darkSchemeID: UUID? = nil,
        globalHotkeysEnabled: Bool = true
    ) {
        self.autoApplyOnDrop = autoApplyOnDrop
        self.libraryViewMode = libraryViewMode
        self.libraryFilter = libraryFilter
        self.isLeftHandedMode = isLeftHandedMode
        self.appearanceAutoSwitchEnabled = appearanceAutoSwitchEnabled
        self.lightSchemeID = lightSchemeID
        self.darkSchemeID = darkSchemeID
        self.globalHotkeysEnabled = globalHotkeysEnabled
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
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        roleEntries: [String: UUID],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.name = trimmed.isEmpty ? "未命名方案" : trimmed
        self.roleEntries = roleEntries
        self.createdAt = createdAt
        self.updatedAt = updatedAt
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
            updated[idx] = scheme
        } else {
            updated.append(scheme)
        }
        return updated
    }

    public func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
