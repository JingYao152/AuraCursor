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

    func add(data: Data, sourceURL: URL, hash: String) throws -> LibraryEntry {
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
            hotspotY: nil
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

    func updateHotspot(id: UUID, hotspot: CGPoint) throws -> LibraryEntry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        var updated = entries
        updated[index].hotspotX = Int(hotspot.x)
        updated[index].hotspotY = Int(hotspot.y)
        try save(updated)
        entries = updated
        return updated[index]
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
