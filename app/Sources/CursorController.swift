import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum CursorAsset {
    case cur(CurFile)
    case ani(AniFile)

    var isAnimated: Bool {
        if case .ani = self { return true }
        return false
    }

    var primaryImage: CGImage {
        switch self {
        case .cur(let file): return file.primary.image
        case .ani(let file): return file.frames[0].image
        }
    }

    var width: Int {
        switch self {
        case .cur(let file): return file.primary.width
        case .ani(let file): return file.width
        }
    }

    var height: Int {
        switch self {
        case .cur(let file): return file.primary.height
        case .ani(let file): return file.height
        }
    }

    var frameCount: Int {
        switch self {
        case .cur: return 1
        case .ani(let file): return file.frameCount
        }
    }

    var frameDelays: [TimeInterval] {
        switch self {
        case .cur: return []
        case .ani(let file): return file.frames.map(\.delay)
        }
    }

    var totalDuration: TimeInterval {
        switch self {
        case .cur: return 0
        case .ani(let file): return file.totalDuration
        }
    }

    var defaultHotspot: CGPoint {
        switch self {
        case .cur(let file): return file.primary.hotspot
        case .ani(let file): return file.hotspot
        }
    }

    var needsCalibration: Bool {
        switch self {
        case .cur(let file): return file.primary.needsCalibration
        case .ani(let file): return file.needsCalibration
        }
    }

    var curFile: CurFile? {
        if case .cur(let file) = self { return file }
        return nil
    }

    var aniFile: AniFile? {
        if case .ani(let file) = self { return file }
        return nil
    }
}

struct ImportedCursor: Identifiable {
    let id: UUID
    let url: URL
    let displayName: String
    let byteCount: Int
    let asset: CursorAsset
    let hotspot: CGPoint
    let needsCalibration: Bool
}

struct ImportResult: Identifiable {
    let id = UUID()
    let fileName: String
    let message: String
    let isError: Bool
}

struct DuplicateRequest: Identifiable {
    let id = UUID()
    let data: Data
    let sourceURL: URL
    let hash: String
    let existing: LibraryEntry
}

@MainActor
final class CursorController: ObservableObject {
    static let shared = CursorController()

    @Published var item: ImportedCursor?
    @Published var errorMessage: String?
    @Published var isTargeted = false
    @Published private(set) var appliedItemID: UUID?
    @Published private(set) var results: [ImportResult] = []
    @Published private(set) var duplicateRequest: DuplicateRequest?
    @Published var isCalibrating = false

    let library = CursorLibrary()

    private let engine = CursorEngine()
    private let key = "com.apple.coregraphics.Arrow"
    private var snapshotDirectory: URL?

    var isCurrentItemApplied: Bool {
        guard let item, let appliedItemID else { return false }
        return item.id == appliedItemID
    }

    private init() {
        let arguments = CommandLine.arguments
        var openURLs: [URL] = []
        var index = 1
        while index < arguments.count {
            if arguments[index] == "--open", index + 1 < arguments.count {
                openURLs.append(URL(fileURLWithPath: arguments[index + 1]))
                index += 2
            } else {
                index += 1
            }
        }
        if !openURLs.isEmpty {
            importFiles(openURLs)
        }
        if arguments.contains("--apply") {
            apply()
        }
    }

    func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }

        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []
        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let nsURL = item as? NSURL {
                    url = nsURL as URL
                } else {
                    url = nil
                }
                guard let url else { return }
                lock.lock()
                urls.append(url)
                lock.unlock()
            }
        }
        group.notify(queue: .main) { [weak self] in
            self?.importFiles(urls)
        }
        return true
    }

    func importFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        results = []
        duplicateRequest = nil

        var lastImported: ImportedCursor?
        let promptOnDuplicate = urls.count == 1
        for url in urls {
            if let imported = importOne(url, promptOnDuplicate: promptOnDuplicate) {
                lastImported = imported
            }
        }
        if let lastImported {
            item = lastImported
        }
    }

    func selectEntry(_ entry: LibraryEntry) {
        duplicateRequest = nil
        do {
            item = try makeImportedCursor(entry: entry)
            errorMessage = nil
        } catch {
            errorMessage = errorDescription(error)
        }
    }

    func keepExistingDuplicate() {
        guard let request = duplicateRequest else { return }
        duplicateRequest = nil
        results.removeDuplicateNotice(for: request.sourceURL.lastPathComponent)
        results.append(ImportResult(
            fileName: request.sourceURL.lastPathComponent,
            message: "已保留现有条目",
            isError: false
        ))
        selectEntry(request.existing)
    }

    func importDuplicateCopy() {
        guard let request = duplicateRequest else { return }
        duplicateRequest = nil
        do {
            results.removeDuplicateNotice(for: request.sourceURL.lastPathComponent)
            let entry = try library.add(
                data: request.data,
                sourceURL: request.sourceURL,
                hash: request.hash
            )
            item = try makeImportedCursor(entry: entry)
            results.append(ImportResult(
                fileName: request.sourceURL.lastPathComponent,
                message: "已导入副本",
                isError: false
            ))
            errorMessage = nil
        } catch {
            errorMessage = errorDescription(error)
        }
    }

    func saveHotspot(_ hotspot: CGPoint) {
        guard let item else { return }
        do {
            guard let entry = try library.updateHotspot(id: item.id, hotspot: hotspot) else {
                return
            }
            self.item = try makeImportedCursor(entry: entry)
            isCalibrating = false
            errorMessage = nil
        } catch {
            errorMessage = errorDescription(error)
        }
    }

    func apply() {
        guard let item else { return }
        duplicateRequest = nil
        do {
            try restoreIfNeeded()
            switch item.asset {
            case .cur(let file):
                snapshotDirectory = try engine.apply(
                    key: key,
                    image: file.primary.image,
                    hotspot: item.hotspot,
                    keep: true
                )
            case .ani(let file):
                do {
                    let sheet = try file.makeSpriteSheet()
                    let extras = [engine.scaled(sheet.image, factor: 2)].compactMap { $0 }
                    snapshotDirectory = try engine.apply(
                        key: key,
                        spriteSheet: sheet.image,
                        size: CGSize(width: file.width, height: file.height),
                        hotspot: item.hotspot,
                        frameCount: UInt(sheet.frameCount),
                        frameDuration: sheet.frameDuration,
                        additionalSheets: extras,
                        keep: true
                    )
                } catch {
                    snapshotDirectory = try engine.apply(
                        key: key,
                        image: file.frames[0].image,
                        hotspot: item.hotspot,
                        keep: true
                    )
                    errorMessage = "动画注册失败，已改用第一帧静态显示：\(errorDescription(error))"
                    appliedItemID = item.id
                    return
                }
            }
            appliedItemID = item.id
            errorMessage = nil
        } catch {
            errorMessage = errorDescription(error)
        }
    }

    func restore() {
        do {
            try restoreIfNeeded()
            errorMessage = nil
        } catch {
            errorMessage = errorDescription(error)
        }
    }

    func restoreForTermination() {
        try? restoreIfNeeded()
    }

    private func importOne(_ url: URL, promptOnDuplicate: Bool) -> ImportedCursor? {
        do {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
               isDirectory.boolValue {
                throw ImportError.message("请拖入单个 .cur 文件；文件夹和 ZIP 将在后续版本支持")
            }
            switch url.pathExtension.lowercased() {
            case "zip":
                throw ImportError.message("当前版本先支持 .cur / .ani；ZIP 将在后续版本加入")
            default:
                break
            }

            let data = try Data(contentsOf: url)
            let asset = try parseAsset(data)
            let hash = CursorLibrary.hash(data)

            if let existing = library.entry(matching: hash) {
                if promptOnDuplicate {
                    duplicateRequest = DuplicateRequest(
                        data: data,
                        sourceURL: url,
                        hash: hash,
                        existing: existing
                    )
                    results.append(ImportResult(
                        fileName: url.lastPathComponent,
                        message: "已存在相同内容，默认保留现有条目",
                        isError: false
                    ))
                } else {
                    results.append(ImportResult(
                        fileName: url.lastPathComponent,
                        message: "已存在相同内容，已保留现有条目",
                        isError: false
                    ))
                }
                return try makeImportedCursor(entry: existing)
            }

            let entry = try library.add(data: data, sourceURL: url, hash: hash)
            results.append(ImportResult(
                fileName: url.lastPathComponent,
                message: summary(for: asset),
                isError: false
            ))
            return try makeImportedCursor(entry: entry)
        } catch {
            results.append(ImportResult(
                fileName: url.lastPathComponent,
                message: errorDescription(error),
                isError: true
            ))
            return nil
        }
    }

    private func makeImportedCursor(entry: LibraryEntry) throws -> ImportedCursor {
        let url = library.fileURL(for: entry)
        let data = try Data(contentsOf: url)
        let asset = try parseAsset(data)
        let width = asset.width
        let height = asset.height

        let hotspot: CGPoint
        let needsCalibration: Bool
        if let x = entry.hotspotX,
           let y = entry.hotspotY,
           x >= 0,
           y >= 0,
           x < width,
           y < height {
            hotspot = CGPoint(x: x, y: y)
            needsCalibration = false
        } else {
            hotspot = asset.defaultHotspot
            needsCalibration = asset.needsCalibration
        }

        return ImportedCursor(
            id: entry.id,
            url: url,
            displayName: entry.fileName,
            byteCount: entry.byteCount,
            asset: asset,
            hotspot: hotspot,
            needsCalibration: needsCalibration
        )
    }

    private func parseAsset(_ data: Data) throws -> CursorAsset {
        if AniParser.looksLikeANI(data) {
            return .ani(try AniParser.parse(data))
        }
        return .cur(try CurParser.parse(data))
    }

    private func summary(for asset: CursorAsset) -> String {
        switch asset {
        case .cur(let file):
            return "已导入 \(file.primary.width)×\(file.primary.height)，\(file.images.count) 个尺寸"
        case .ani(let file):
            let duration = String(format: "%.2f", file.totalDuration)
            return "已导入动画 \(file.width)×\(file.height)，\(file.frameCount) 帧，总时长 \(duration) s"
        }
    }

    private func restoreIfNeeded() throws {
        guard let snapshotDirectory else { return }
        try engine.restore(keys: [key], from: snapshotDirectory)
        self.snapshotDirectory = nil
        appliedItemID = nil
    }

    private func errorDescription(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? "\(error)"
    }
}

private extension Array where Element == ImportResult {
    mutating func removeDuplicateNotice(for fileName: String) {
        guard let last,
              last.fileName == fileName,
              last.message.hasPrefix("已存在相同内容") else { return }
        removeLast()
    }
}

private enum ImportError: Error, LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text):
            return text
        }
    }
}
