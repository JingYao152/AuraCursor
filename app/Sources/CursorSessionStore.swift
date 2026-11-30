import Foundation

struct CursorSessionState: Codable, Equatable {
    var lastAppliedEntryID: UUID?
    var appliedEntriesByRole: [String: UUID]?
    var activeSessionApplied: Bool
    var cleanExit: Bool
    var wantsLaunchAtLogin: Bool
    var hasAcknowledgedFirstLaunchDisclosure: Bool?
    var originalSystemCursorScale: Float?
    var lastFailureReason: String?
    var updatedAt: Date

    static let empty = CursorSessionState(
        lastAppliedEntryID: nil,
        appliedEntriesByRole: nil,
        activeSessionApplied: false,
        cleanExit: true,
        wantsLaunchAtLogin: false,
        hasAcknowledgedFirstLaunchDisclosure: nil,
        originalSystemCursorScale: nil,
        lastFailureReason: nil,
        updatedAt: Date()
    )

    var didExitUncleanlyWhileApplied: Bool {
        activeSessionApplied && !cleanExit
    }

    /// 向后兼容解析：优先读取 `appliedEntriesByRole`，旧版仅存在 `lastAppliedEntryID` 时自动迁移为 `.arrow`
    var resolvedEntriesByRole: [CursorRole: UUID] {
        if let raw = appliedEntriesByRole, !raw.isEmpty {
            var map: [CursorRole: UUID] = [:]
            for (key, id) in raw {
                if let role = CursorRole(rawValue: key), role.isSystemApplicable {
                    map[role] = id
                }
            }
            return map
        }
        if let legacyID = lastAppliedEntryID {
            return [.arrow: legacyID]
        }
        return [:]
    }

    mutating func setAppliedEntries(_ map: [CursorRole: UUID]) {
        if map.isEmpty {
            appliedEntriesByRole = nil
            lastAppliedEntryID = nil
        } else {
            var encoded: [String: UUID] = [:]
            for (role, id) in map {
                encoded[role.rawValue] = id
            }
            appliedEntriesByRole = encoded
            lastAppliedEntryID = CursorRole.systemApplicableRoles.compactMap { map[$0] }.first
        }
    }
}

final class CursorSessionStore {
    let baseDirectory: URL
    let snapshotDirectory: URL
    private let sessionURL: URL

    init(baseDirectory: URL? = nil) {
        let base = baseDirectory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AuraCursor", isDirectory: true)
        self.baseDirectory = base
        self.snapshotDirectory = base.appendingPathComponent("snapshot", isDirectory: true)
        self.sessionURL = base.appendingPathComponent("session.json", isDirectory: false)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    func load() -> CursorSessionState {
        guard let data = try? Data(contentsOf: sessionURL),
              let decoded = try? JSONDecoder().decode(CursorSessionState.self, from: data) else {
            return .empty
        }
        return decoded
    }

    func save(_ state: CursorSessionState) {
        var copy = state
        copy.updatedAt = Date()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(copy) else { return }
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? data.write(to: sessionURL, options: .atomic)
    }

    func clearSnapshot() {
        try? FileManager.default.removeItem(at: snapshotDirectory)
    }

    func clearAll() {
        clearSnapshot()
        try? FileManager.default.removeItem(at: sessionURL)
    }
}
