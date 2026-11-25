import Foundation

struct CursorSessionState: Codable, Equatable {
    var lastAppliedEntryID: UUID?
    var activeSessionApplied: Bool
    var cleanExit: Bool
    var wantsLaunchAtLogin: Bool
    var lastFailureReason: String?
    var updatedAt: Date

    static let empty = CursorSessionState(
        lastAppliedEntryID: nil,
        activeSessionApplied: false,
        cleanExit: true,
        wantsLaunchAtLogin: false,
        lastFailureReason: nil,
        updatedAt: Date()
    )

    var didExitUncleanlyWhileApplied: Bool {
        activeSessionApplied && !cleanExit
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
