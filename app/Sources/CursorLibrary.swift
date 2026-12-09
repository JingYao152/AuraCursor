import CryptoKit
import Foundation

struct LibraryEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let fileName: String
    let storedFileName: String
    let sha256: String
    let byteCount: Int
    let importedAt: Date
    var hotspotX: Int?
    var hotspotY: Int?
    var logicalSize: Int? = nil
    var animationSpeed: Double? = nil
    var visualEffect: CursorVisualEffect? = nil
    var packID: UUID?
    var packName: String?
    var schemeName: String?
    var role: CursorRole?

    /// 单文件导入（role == nil）与 Normal Select（.arrow）在 MVP 中均可应用到系统箭头
    var isApplicableInMVP: Bool {
        role?.isApplicableInMVP ?? true
    }
}

struct PackEntryCommitItem {
    let role: CursorRole?
    let fileName: String
    let data: Data
    let hash: String
}

struct PackCommitSummary {
    let addedEntries: [LibraryEntry]
    let keptEntries: [(entry: LibraryEntry, role: CursorRole?, upgradedToApplicable: Bool)]
}

@MainActor
final class CursorLibrary: ObservableObject {
    @Published private(set) var entries: [LibraryEntry] = []

    let directory: URL

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AuraCursor/library", isDirectory: true)
        self.directory = base
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        load()
    }

    func entry(id: UUID) -> LibraryEntry? {
        entries.first { $0.id == id }
    }

    func entry(matching hash: String) -> LibraryEntry? {
        entries.first { $0.sha256 == hash }
    }

    func fileURL(for entry: LibraryEntry) -> URL {
        directory.appendingPathComponent(entry.storedFileName)
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func add(
        data: Data,
        sourceURL: URL,
        hash: String,
        packID: UUID? = nil,
        packName: String? = nil,
        schemeName: String? = nil,
        role: CursorRole? = nil
    ) throws -> LibraryEntry {
        let id = UUID()
        let ext = sourceURL.pathExtension.lowercased()
        let storedFileName = "\(id.uuidString).\(ext.isEmpty ? "cur" : ext)"
        let finalURL = directory.appendingPathComponent(storedFileName)
        let tempURL = directory.appendingPathComponent(".tmp-\(id.uuidString)")

        try data.write(to: tempURL, options: .atomic)
        do {
            try FileManager.default.moveItem(at: tempURL, to: finalURL)
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
            throw error
        }

        let entry = LibraryEntry(
            id: id,
            fileName: sourceURL.lastPathComponent,
            storedFileName: storedFileName,
            sha256: hash,
            byteCount: data.count,
            importedAt: Date(),
            hotspotX: nil,
            hotspotY: nil,
            packID: packID,
            packName: packName,
            schemeName: schemeName,
            role: role
        )
        let updated = entries + [entry]
        do {
            try save(updated)
        } catch {
            try? FileManager.default.removeItem(at: finalURL)
            throw error
        }
        entries = updated
        return entry
    }

    /// 原子批量提交指针包角色或散文件条目：
    /// - 默认重复哈希保留已有条目及其已保存的热点校准；
    /// - 绝不将既有可应用条目降级为不可应用；若既有条目不可应用而本次作为可应用条目导入，则升级为可应用；
    /// - `allowDuplicates == true` 时显式导入副本（用于重复 ZIP 用户主动选择“导入副本”）。
    func addPackEntries(
        packName: String,
        schemeName: String?,
        items: [PackEntryCommitItem],
        allowDuplicates: Bool = false
    ) throws -> PackCommitSummary {
        let packID = UUID()
        let fm = FileManager.default

        var updated = entries
        var addedEntries: [LibraryEntry] = []
        var keptEntries: [(entry: LibraryEntry, role: CursorRole?, upgradedToApplicable: Bool)] = []
        var stagedMoves: [(temp: URL, final: URL)] = []
        var movedFinals: [URL] = []
        var seenBatchHashes: Set<String> = []

        do {
            for item in items {
                let itemApplicable = item.role?.isApplicableInMVP ?? true
                if !allowDuplicates, let existingIndex = updated.firstIndex(where: { $0.sha256 == item.hash }) {
                    var existing = updated[existingIndex]
                    var upgraded = false
                    if !existing.isApplicableInMVP && itemApplicable {
                        existing.role = item.role ?? .arrow
                        updated[existingIndex] = existing
                        upgraded = true
                    }
                    keptEntries.append((entry: existing, role: item.role, upgradedToApplicable: upgraded))
                    continue
                }

                if !allowDuplicates {
                    guard seenBatchHashes.insert(item.hash).inserted else { continue }
                }

                let id = UUID()
                let ext = (item.fileName as NSString).pathExtension.lowercased()
                let storedFileName = "\(id.uuidString).\(ext.isEmpty ? "cur" : ext)"
                let tempURL = directory.appendingPathComponent(".tmp-\(id.uuidString)")
                let finalURL = directory.appendingPathComponent(storedFileName)

                try item.data.write(to: tempURL, options: .atomic)
                stagedMoves.append((temp: tempURL, final: finalURL))

                let entry = LibraryEntry(
                    id: id,
                    fileName: item.fileName,
                    storedFileName: storedFileName,
                    sha256: item.hash,
                    byteCount: item.data.count,
                    importedAt: Date(),
                    hotspotX: nil,
                    hotspotY: nil,
                    packID: packID,
                    packName: packName,
                    schemeName: schemeName,
                    role: item.role
                )
                addedEntries.append(entry)
                updated.append(entry)
            }

            for move in stagedMoves {
                try fm.moveItem(at: move.temp, to: move.final)
                movedFinals.append(move.final)
            }

            if updated != entries {
                try save(updated)
                entries = updated
            }

            return PackCommitSummary(addedEntries: addedEntries, keptEntries: keptEntries)
        } catch {
            for move in stagedMoves {
                try? fm.removeItem(at: move.temp)
            }
            for finalURL in movedFinals {
                try? fm.removeItem(at: finalURL)
            }
            throw error
        }
    }

    func updateHotspot(id: UUID, hotspot: CGPoint) throws -> LibraryEntry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        var updated = entries
        updated[index].hotspotX = Int(hotspot.x)
        updated[index].hotspotY = Int(hotspot.y)
        try save(updated)
        entries = updated
        return updated[index]
    }

    func updateLogicalSize(id: UUID, logicalSize: Int, scaledHotspot: CGPoint? = nil) throws -> LibraryEntry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        var updated = entries
        updated[index].logicalSize = SvgFile.clampedLogicalSize(logicalSize)
        if let scaledHotspot {
            updated[index].hotspotX = Int(scaledHotspot.x)
            updated[index].hotspotY = Int(scaledHotspot.y)
        }
        try save(updated)
        entries = updated
        return updated[index]
    }

    func updateRole(id: UUID, role: CursorRole?) throws -> LibraryEntry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        var updated = entries
        updated[index].role = role
        try save(updated)
        entries = updated
        return updated[index]
    }

    func updateAnimationSpeed(id: UUID, speed: Double) throws -> LibraryEntry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        let clamped = AniFile.clampedSpeed(speed)
        var updated = entries
        updated[index].animationSpeed = abs(clamped - 1.0) < 0.001 ? nil : clamped
        try save(updated)
        entries = updated
        return updated[index]
    }

    func updateVisualEffect(id: UUID, effect: CursorVisualEffect) throws -> LibraryEntry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        var updated = entries
        updated[index].visualEffect = effect.isIdentity ? nil : effect
        try save(updated)
        entries = updated
        return updated[index]
    }

    func updateVisualEffect(forIDs ids: [UUID], effect: CursorVisualEffect) throws -> [LibraryEntry] {
        let idSet = Set(ids)
        guard !idSet.isEmpty else { return [] }
        let normalizedEffect: CursorVisualEffect? = effect.isIdentity ? nil : effect
        var updated = entries
        var changedEntries: [LibraryEntry] = []
        for index in updated.indices where idSet.contains(updated[index].id) {
            if updated[index].visualEffect != normalizedEffect {
                updated[index].visualEffect = normalizedEffect
                changedEntries.append(updated[index])
            }
        }
        guard !changedEntries.isEmpty else { return [] }
        try save(updated)
        entries = updated
        return changedEntries
    }

    func updateVisualEffects(_ effectsByID: [UUID: CursorVisualEffect?]) throws -> [LibraryEntry] {
        guard !effectsByID.isEmpty else { return [] }
        var updated = entries
        var changedEntries: [LibraryEntry] = []
        for index in updated.indices {
            let entryID = updated[index].id
            guard let targetRaw = effectsByID[entryID] else { continue }
            let normalizedTarget: CursorVisualEffect? = (targetRaw?.isIdentity ?? true) ? nil : targetRaw
            if updated[index].visualEffect != normalizedTarget {
                updated[index].visualEffect = normalizedTarget
                changedEntries.append(updated[index])
            }
        }
        guard !changedEntries.isEmpty else { return [] }
        try save(updated)
        entries = updated
        return changedEntries
    }

    @discardableResult
    func remove(id: UUID) throws -> LibraryEntry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = entries[index]
        var updated = entries
        updated.remove(at: index)
        try save(updated)
        entries = updated
        try? FileManager.default.removeItem(at: fileURL(for: removed))
        return removed
    }

    private var indexURL: URL {
        directory.appendingPathComponent("library.json")
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([LibraryEntry].self, from: data) else {
            return
        }
        entries = decoded
    }

    private func save(_ entries: [LibraryEntry]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(entries)
        try data.write(to: indexURL, options: .atomic)
    }
}
