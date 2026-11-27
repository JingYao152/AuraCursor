import AppKit
import CoreGraphics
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

enum EngineHealthState: Equatable {
    case ready(osVersion: String, displaySummary: String)
    case readyWithNotice(osVersion: String, displaySummary: String, notice: String)
    case unavailable(reason: String)

    var canApply: Bool {
        switch self {
        case .ready, .readyWithNotice:
            return true
        case .unavailable:
            return false
        }
    }

    var noticeText: String? {
        switch self {
        case .ready:
            return nil
        case .readyWithNotice(_, _, let notice):
            return notice
        case .unavailable(let reason):
            return reason
        }
    }

    var shortLabel: String {
        switch self {
        case .ready:
            return "引擎正常"
        case .readyWithNotice:
            return "未测试环境"
        case .unavailable:
            return "引擎受限"
        }
    }
}

struct LibraryEntrySummary {
    let thumbnail: NSImage
    let isAnimated: Bool
    let width: Int
    let height: Int
    let frameCount: Int
    let needsCalibration: Bool
}

struct ImportedCursor: Identifiable {
    let id: UUID
    let url: URL
    let displayName: String
    let byteCount: Int
    let asset: CursorAsset
    let hotspot: CGPoint
    let needsCalibration: Bool
    let packName: String?
    let schemeName: String?
    let role: CursorRole?

    var isApplicableInMVP: Bool {
        role?.isApplicableInMVP ?? true
    }
}

struct ImportResult: Identifiable {
    let id = UUID()
    let fileName: String
    let message: String
    let isError: Bool
}

enum ImportReportStatus {
    case success
    case partialSuccess
    case failed
}

enum ImportReportItemKind {
    case imported
    case keptExisting
    case skipped
    case failed

    var label: String {
        switch self {
        case .imported: return "已入库"
        case .keptExisting: return "保留现有"
        case .skipped: return "已跳过"
        case .failed: return "失败"
        }
    }

    var iconName: String {
        switch self {
        case .imported: return "checkmark.circle.fill"
        case .keptExisting: return "arrow.triangle.2.circlepath.circle.fill"
        case .skipped: return "exclamationmark.triangle.fill"
        case .failed: return "xmark.octagon.fill"
        }
    }

    var color: Color {
        switch self {
        case .imported: return .green
        case .keptExisting: return .accentColor
        case .skipped: return .orange
        case .failed: return .red
        }
    }
}

struct ImportReportItem: Identifiable {
    let id = UUID()
    let kind: ImportReportItemKind
    let displayTarget: String
    let message: String
}

struct ImportReport: Identifiable {
    let id = UUID()
    let status: ImportReportStatus
    let sourceBadge: String?
    let title: String
    let summaryLine: String
    let items: [ImportReportItem]
    let warnings: [String]
    let nextStepSuggestion: String?
    let canImportDuplicateCopy: Bool
}

struct PendingSchemeSelection: Identifiable {
    let id = UUID()
    let inspection: FolderInspection
    let remainingURLs: [URL]
    let zipInspection: ZipInspection?

    init(inspection: FolderInspection, remainingURLs: [URL], zipInspection: ZipInspection? = nil) {
        self.inspection = inspection
        self.remainingURLs = remainingURLs
        self.zipInspection = zipInspection
    }

    var folderName: String { zipInspection?.zipFileName ?? inspection.folderName }
    var schemes: [InfScheme] { inspection.parseResult.schemes }
}

struct DuplicateRequest: Identifiable {
    let id = UUID()
    let data: Data
    let sourceURL: URL
    let hash: String
    let existing: LibraryEntry
}

private struct AppliedCursorExpectation {
    let entryID: UUID
    let size: CGSize
    let hotspot: CGPoint
    let frameCount: UInt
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
    @Published private(set) var summaries: [UUID: LibraryEntrySummary] = [:]
    @Published var isCalibrating = false

    @Published private(set) var isImporting = false
    @Published private(set) var canCancelImport = false
    @Published var pendingSchemeSelection: PendingSchemeSelection?
    @Published private(set) var importReport: ImportReport?

    @Published private(set) var healthState: EngineHealthState = .unavailable(reason: "正在检测 CGS 引擎状态…")
    @Published private(set) var crashRecoveryNotice: String?
    @Published private(set) var lifecycleNotice: String?
    @Published var isConfirmingReset = false

    let library = CursorLibrary()
    let loginItemManager = LoginItemManager()

    private let sessionStore = CursorSessionStore()
    private let engine = CursorEngine()
    private let key = "com.apple.coregraphics.Arrow"
    private var sessionState: CursorSessionState = .empty
    private var appliedExpectation: AppliedCursorExpectation?
    private var applyGeneration: UInt64 = 0
    private var lifecycleObserver: SystemLifecycleObserver?
    private var retryWorkItem: DispatchWorkItem?
    private var crashRecoveredEntryID: UUID?
    private var activeImportTask: Task<Void, Never>?

    // 混合导入批次累积状态（遇到多方案文件夹/ZIP 暂停等待用户选择时暂存）
    private var activeBatchItems: [ImportReportItem] = []
    private var activeBatchWarnings: [String] = []
    private var activeBatchSuccessCount = 0
    private var activeBatchKeptCount = 0
    private var activeBatchSkippedOrFailedCount = 0
    private var activeBatchTitle: String?
    private var activeBatchSourceBadge: String?
    private var activeBatchPreferredEntry: LibraryEntry?
    private var activeBatchDuplicateCopyBatches: [(packName: String, schemeName: String?, items: [PackEntryCommitItem])] = []
    private var pendingDuplicateCopyBatches: [(packName: String, schemeName: String?, items: [PackEntryCommitItem])] = []

    var isCurrentItemApplied: Bool {
        guard let item, let appliedItemID else { return false }
        return item.id == appliedItemID
    }

    var appliedDisplayName: String? {
        appliedItemID.flatMap { library.entry(id: $0)?.fileName }
    }

    var canReapplyAfterCrash: Bool {
        guard let id = crashRecoveredEntryID else { return false }
        return healthState.canApply && library.entry(id: id) != nil
    }

    private init() {
        ZipPackImporter.cleanupStaleTemporaryDirectories()
        refreshSummaries()
        sessionState = sessionStore.load()
        loginItemManager.refreshStatus(expectedEnabled: sessionState.wantsLaunchAtLogin)
        runHealthCheck()
        setupLifecycleObserver()

        let recoveredFromCrash = handleStartupSessionRecoveryIfNeeded()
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
            if arguments.contains("--apply") {
                apply()
            }
        } else if !recoveredFromCrash {
            restorePreviousSessionOnStartup()
        } else if let crashedID = crashRecoveredEntryID, let entry = library.entry(id: crashedID) {
            selectEntry(entry)
        } else if let latest = library.entries.last {
            selectEntry(latest)
        }
    }

    func runHealthCheck() {
        let probe = engine.probeHealth(key: key)
        let displayEval = evaluateDisplayConfiguration()

        if probe.osVersion.majorVersion < 15 {
            healthState = .unavailable(
                reason: "当前系统为 macOS \(probe.osVersion.majorVersion).\(probe.osVersion.minorVersion)，AuraCursor 需要 macOS 15 或更高版本。系统光标保持不变，仍可导入、试玩与校准。"
            )
            return
        }

        guard probe.isReadable else {
            let detail = probe.errorMessage ?? "CGS 光标探测失败"
            healthState = .unavailable(
                reason: "当前系统暂不支持 CGS 光标替换（\(detail)）。系统光标保持不变，你仍可导入、试玩与校准。"
            )
            return
        }

        var notices: [String] = []
        if probe.osVersion.majorVersion != 15 {
            notices.append("当前 macOS \(probe.osVersion.majorVersion) 尚未在支持矩阵内完整验证，如遇光标异常可随时通过菜单栏恢复。")
        }
        if let displayNotice = displayEval.notice {
            notices.append(displayNotice)
        }

        if notices.isEmpty {
            healthState = .ready(osVersion: probe.osVersionString, displaySummary: displayEval.summary)
        } else {
            healthState = .readyWithNotice(
                osVersion: probe.osVersionString,
                displaySummary: displayEval.summary,
                notice: notices.joined(separator: " ")
            )
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        sessionState.wantsLaunchAtLogin = enabled
        sessionStore.save(sessionState)
        do {
            try loginItemManager.setEnabled(enabled)
            errorMessage = nil
        } catch {
            errorMessage = errorDescription(error)
        }
    }

    func reapplyLastEntryAfterCrash() {
        guard let id = crashRecoveredEntryID, let entry = library.entry(id: id) else {
            crashRecoveryNotice = nil
            return
        }
        selectEntry(entry)
        crashRecoveryNotice = nil
        crashRecoveredEntryID = nil
        apply()
    }

    func dismissCrashRecoveryNotice() {
        crashRecoveryNotice = nil
        crashRecoveredEntryID = nil
    }

    func dismissLifecycleNotice() {
        lifecycleNotice = nil
    }

    func dismissImportReport() {
        importReport = nil
    }

    func requestResetConfirmation() {
        isConfirmingReset = true
    }

    func resetAndRemoveAll() {
        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1

        restoreSystemCursorSafely(clearPersistentSnapshot: true)
        loginItemManager.unregisterIfNeeded()

        sessionState = .empty
        sessionStore.clearAll()
        appliedItemID = nil
        appliedExpectation = nil
        crashRecoveryNotice = nil
        crashRecoveredEntryID = nil
        errorMessage = nil
        lifecycleNotice = "已恢复系统默认光标、注销登录自启并清除应用会话状态（光标库与原始文件未删除）。"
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
        activeImportTask?.cancel()
        activeImportTask = nil
        pendingSchemeSelection?.zipInspection?.cleanup()

        results = []
        duplicateRequest = nil
        importReport = nil
        pendingSchemeSelection = nil
        pendingDuplicateCopyBatches = []

        resetActiveBatchState()
        isImporting = true
        canCancelImport = true

        let singleInput = urls.count == 1
        activeImportTask = Task { [weak self] in
            await self?.processImportQueueAsync(urls, singleInputBatch: singleInput)
        }
    }

    func cancelActiveImport() {
        activeImportTask?.cancel()
        activeImportTask = nil
        pendingSchemeSelection?.zipInspection?.cleanup()
        pendingSchemeSelection = nil
        isImporting = false
        canCancelImport = false
        resetActiveBatchState()
        lifecycleNotice = "已取消导入并清理临时文件，本地库未发生变化。"
    }

    func confirmSchemeSelection(_ scheme: InfScheme) {
        guard let pending = pendingSchemeSelection else { return }
        pendingSchemeSelection = nil
        isImporting = true
        canCancelImport = true

        activeImportTask = Task { [weak self] in
            guard let self else {
                pending.zipInspection?.cleanup()
                return
            }
            if let zipInspection = pending.zipInspection {
                await self.commitZipContentsAsync(
                    inspection: zipInspection,
                    selectedInf: pending.inspection,
                    selectedScheme: scheme
                )
                zipInspection.cleanup()
            } else {
                self.commitFolderScheme(scheme, inspection: pending.inspection)
            }
            guard !Task.isCancelled else { return }
            await self.processImportQueueAsync(pending.remainingURLs, singleInputBatch: false)
        }
    }

    func cancelSchemeSelection() {
        guard let pending = pendingSchemeSelection else { return }
        pendingSchemeSelection = nil
        pending.zipInspection?.cleanup()
        if pending.remainingURLs.isEmpty && activeBatchItems.isEmpty {
            isImporting = false
            canCancelImport = false
            resetActiveBatchState()
            return
        }
        activeBatchItems.append(ImportReportItem(
            kind: .skipped,
            displayTarget: pending.folderName,
            message: "已取消多方案选择，未导入"
        ))
        activeBatchSkippedOrFailedCount += 1
        isImporting = true
        canCancelImport = true
        activeImportTask = Task { [weak self] in
            await self?.processImportQueueAsync(pending.remainingURLs, singleInputBatch: false)
        }
    }

    func importDuplicatePackCopies() {
        guard !pendingDuplicateCopyBatches.isEmpty else { return }
        let batches = pendingDuplicateCopyBatches
        pendingDuplicateCopyBatches = []

        var reportItems: [ImportReportItem] = []
        var addedCount = 0
        var preferred: LibraryEntry?
        let title = importReport?.title ?? "导入副本"
        let badge = importReport?.sourceBadge

        for batch in batches {
            do {
                let summary = try library.addPackEntries(
                    packName: batch.packName,
                    schemeName: batch.schemeName,
                    items: batch.items,
                    allowDuplicates: true
                )
                for entry in summary.addedEntries {
                    if let imported = try? makeImportedCursor(entry: entry) {
                        cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
                    }
                    let target = entry.role.map { "\($0.displayName)（\(entry.fileName)）" } ?? entry.fileName
                    reportItems.append(ImportReportItem(
                        kind: .imported,
                        displayTarget: target,
                        message: "已导入副本"
                    ))
                    addedCount += 1
                    if preferred == nil || (preferred?.isApplicableInMVP == false && entry.isApplicableInMVP) {
                        preferred = entry
                    }
                }
            } catch {
                reportItems.append(ImportReportItem(
                    kind: .failed,
                    displayTarget: batch.packName,
                    message: errorDescription(error)
                ))
            }
        }

        if let preferred {
            selectEntry(preferred)
        }
        importReport = ImportReport(
            status: addedCount > 0 ? .success : .failed,
            sourceBadge: badge,
            title: title,
            summaryLine: "已导入副本 \(addedCount) 个",
            items: reportItems,
            warnings: [],
            nextStepSuggestion: nil,
            canImportDuplicateCopy: false
        )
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
            message: "已保留现有条目与校准",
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
            let imported = try makeImportedCursor(entry: entry)
            cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
            item = imported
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
        let wasApplied = isCurrentItemApplied
        do {
            guard let entry = try library.updateHotspot(id: item.id, hotspot: hotspot) else {
                return
            }
            let updated = try makeImportedCursor(entry: entry)
            self.item = updated
            cacheSummary(for: entry, asset: updated.asset, needsCalibration: updated.needsCalibration)
            isCalibrating = false
            errorMessage = nil
            if wasApplied {
                apply()
            }
        } catch {
            errorMessage = errorDescription(error)
        }
    }

    func removeEntry(_ entry: LibraryEntry) {
        do {
            if appliedItemID == entry.id {
                restore()
            } else if sessionState.lastAppliedEntryID == entry.id {
                sessionState.lastAppliedEntryID = nil
                sessionStore.save(sessionState)
            }
            try library.remove(id: entry.id)
            summaries.removeValue(forKey: entry.id)
            if duplicateRequest?.existing.id == entry.id {
                duplicateRequest = nil
            }
            if crashRecoveredEntryID == entry.id {
                crashRecoveredEntryID = nil
            }
            if item?.id == entry.id {
                if let fallback = library.entries.last {
                    selectEntry(fallback)
                } else {
                    item = nil
                }
            }
            errorMessage = nil
        } catch {
            errorMessage = errorDescription(error)
        }
    }

    func dismissResults() {
        results = []
    }

    func dismissError() {
        errorMessage = nil
    }

    func summary(for entry: LibraryEntry) -> LibraryEntrySummary? {
        if let cached = summaries[entry.id] {
            return cached
        }
        guard let imported = try? makeImportedCursor(entry: entry) else {
            return nil
        }
        let summary = makeSummary(asset: imported.asset, needsCalibration: imported.needsCalibration)
        summaries[entry.id] = summary
        return summary
    }

    func apply() {
        guard let item else { return }
        apply(cursor: item, isAutomatic: false)
    }

    func restore() {
        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1

        restoreSystemCursorSafely(clearPersistentSnapshot: true)
        appliedItemID = nil
        appliedExpectation = nil
        sessionState.lastAppliedEntryID = nil
        sessionState.activeSessionApplied = false
        sessionState.cleanExit = true
        sessionState.lastFailureReason = nil
        sessionStore.save(sessionState)
        errorMessage = nil
    }

    func restoreForTermination() {
        activeImportTask?.cancel()
        activeImportTask = nil
        pendingSchemeSelection?.zipInspection?.cleanup()
        pendingSchemeSelection = nil

        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1

        let hadAppliedCursor = appliedItemID != nil || sessionState.activeSessionApplied
        if hadAppliedCursor {
            restoreSystemCursorSafely(clearPersistentSnapshot: true)
        }
        appliedItemID = nil
        appliedExpectation = nil
        sessionState.activeSessionApplied = false
        sessionState.cleanExit = true
        sessionStore.save(sessionState)
    }

    // MARK: - Import Pipeline

    private func resetActiveBatchState() {
        activeBatchItems = []
        activeBatchWarnings = []
        activeBatchSuccessCount = 0
        activeBatchKeptCount = 0
        activeBatchSkippedOrFailedCount = 0
        activeBatchTitle = nil
        activeBatchSourceBadge = nil
        activeBatchPreferredEntry = nil
        activeBatchDuplicateCopyBatches = []
    }

    private func processImportQueueAsync(_ urls: [URL], singleInputBatch: Bool) async {
        var index = 0
        while index < urls.count {
            if Task.isCancelled { return }
            let url = urls[index]
            let remaining = Array(urls[(index + 1)...])
            var isDirectory: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)

            if exists && isDirectory.boolValue {
                do {
                    let inspection = try FolderPackImporter.inspect(folderURL: url)
                    if inspection.isMultiScheme {
                        isImporting = false
                        canCancelImport = false
                        pendingSchemeSelection = PendingSchemeSelection(
                            inspection: inspection,
                            remainingURLs: remaining
                        )
                        return
                    }
                    commitFolderScheme(inspection.parseResult.schemes[0], inspection: inspection)
                } catch {
                    let detail = errorDescription(error)
                    activeBatchItems.append(ImportReportItem(
                        kind: .failed,
                        displayTarget: url.lastPathComponent,
                        message: detail
                    ))
                    activeBatchSkippedOrFailedCount += 1
                    if activeBatchTitle == nil {
                        activeBatchTitle = url.lastPathComponent
                    }
                }
            } else if url.pathExtension.lowercased() == "zip" {
                activeBatchSourceBadge = "来自 ZIP"
                if activeBatchTitle == nil {
                    activeBatchTitle = url.lastPathComponent
                }
                do {
                    let inspection = try await Task.detached(priority: .userInitiated) {
                        try ZipPackImporter.inspect(zipURL: url, shouldCancel: { Task.isCancelled })
                    }.value
                    if Task.isCancelled {
                        inspection.cleanup()
                        return
                    }
                    if let primaryInf = inspection.infInspections.first, primaryInf.isMultiScheme {
                        isImporting = false
                        canCancelImport = false
                        pendingSchemeSelection = PendingSchemeSelection(
                            inspection: primaryInf,
                            remainingURLs: remaining,
                            zipInspection: inspection
                        )
                        return
                    }
                    let primaryInf = inspection.infInspections.first
                    let primaryScheme = primaryInf?.parseResult.schemes.first
                    await commitZipContentsAsync(
                        inspection: inspection,
                        selectedInf: primaryInf,
                        selectedScheme: primaryScheme
                    )
                    inspection.cleanup()
                    if Task.isCancelled { return }
                } catch is CancellationError {
                    return
                } catch let error as ZipPackError {
                    if case .noValidCursors(let skippedItems) = error, !skippedItems.isEmpty {
                        for skipped in skippedItems {
                            let target = skipped.role.map { "\($0.displayName)（\(skipped.fileName)）" } ?? skipped.fileName
                            activeBatchItems.append(ImportReportItem(
                                kind: .failed,
                                displayTarget: target,
                                message: skipped.reason
                            ))
                            activeBatchSkippedOrFailedCount += 1
                        }
                    } else {
                        activeBatchItems.append(ImportReportItem(
                            kind: .failed,
                            displayTarget: url.lastPathComponent,
                            message: errorDescription(error)
                        ))
                        activeBatchSkippedOrFailedCount += 1
                    }
                } catch {
                    activeBatchItems.append(ImportReportItem(
                        kind: .failed,
                        displayTarget: url.lastPathComponent,
                        message: errorDescription(error)
                    ))
                    activeBatchSkippedOrFailedCount += 1
                }
            } else {
                if singleInputBatch {
                    if let imported = importSingleFile(url, promptOnDuplicate: true) {
                        item = imported
                    }
                    isImporting = false
                    canCancelImport = false
                    activeImportTask = nil
                    resetActiveBatchState()
                    return
                } else {
                    importSingleFileIntoBatch(url)
                }
            }
            index += 1
        }

        if !Task.isCancelled {
            finishActiveBatchImport()
        }
    }

    private func commitZipContentsAsync(
        inspection: ZipInspection,
        selectedInf: FolderInspection?,
        selectedScheme: InfScheme?
    ) async {
        activeBatchSourceBadge = "来自 ZIP"
        if let selectedScheme {
            activeBatchTitle = "\(inspection.zipFileName) · \(selectedScheme.name)"
        } else {
            activeBatchTitle = inspection.zipFileName
        }

        do {
            let outcome = try await Task.detached(priority: .userInitiated) {
                try ZipPackImporter.importContents(
                    from: inspection,
                    selectedInfInspection: selectedInf,
                    selectedScheme: selectedScheme,
                    shouldCancel: { Task.isCancelled }
                )
            }.value
            if Task.isCancelled { return }

            activeBatchWarnings.append(contentsOf: outcome.warnings)

            var commitItems: [PackEntryCommitItem] = []
            for parsed in outcome.schemeCursors {
                commitItems.append(PackEntryCommitItem(
                    role: parsed.role,
                    fileName: parsed.fileName,
                    data: parsed.data,
                    hash: CursorLibrary.hash(parsed.data)
                ))
            }
            for loose in outcome.looseCursors {
                commitItems.append(PackEntryCommitItem(
                    role: nil,
                    fileName: loose.fileName,
                    data: loose.data,
                    hash: CursorLibrary.hash(loose.data)
                ))
            }

            activeBatchDuplicateCopyBatches.append((
                packName: outcome.packName,
                schemeName: outcome.schemeName,
                items: commitItems
            ))

            let summary = try library.addPackEntries(
                packName: outcome.packName,
                schemeName: outcome.schemeName,
                items: commitItems
            )

            for entry in summary.addedEntries {
                if let imported = try? makeImportedCursor(entry: entry) {
                    cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
                }
                if let role = entry.role {
                    let applyNote = entry.isApplicableInMVP ? "可应用到系统箭头" : "已保存，MVP 暂不应用"
                    activeBatchItems.append(ImportReportItem(
                        kind: .imported,
                        displayTarget: "\(role.displayName)（\(entry.fileName)）",
                        message: applyNote
                    ))
                } else {
                    let label = outcome.schemeName != nil ? "未关联角色（独立光标），可应用到系统箭头" : "散文件光标，可应用到系统箭头"
                    activeBatchItems.append(ImportReportItem(
                        kind: .imported,
                        displayTarget: entry.fileName,
                        message: label
                    ))
                }
                activeBatchSuccessCount += 1
                updatePreferredSelection(with: entry)
            }

            for kept in summary.keptEntries {
                let target = kept.role.map { "\($0.displayName)（\(kept.entry.fileName)）" } ?? kept.entry.fileName
                let detail = kept.upgradedToApplicable
                    ? "已保留现有条目与校准，并升级为可应用箭头"
                    : "已保留现有条目与校准"
                activeBatchItems.append(ImportReportItem(
                    kind: .keptExisting,
                    displayTarget: target,
                    message: detail
                ))
                activeBatchKeptCount += 1
                updatePreferredSelection(with: kept.entry)
            }

            for skipped in outcome.skipped {
                let target = skipped.role.map { "\($0.displayName)（\(skipped.fileName)）" } ?? skipped.fileName
                activeBatchItems.append(ImportReportItem(
                    kind: .skipped,
                    displayTarget: target,
                    message: skipped.reason
                ))
                activeBatchSkippedOrFailedCount += 1
            }
        } catch is CancellationError {
            return
        } catch let error as ZipPackError {
            if case .noValidCursors(let skippedItems) = error, !skippedItems.isEmpty {
                for skipped in skippedItems {
                    let target = skipped.role.map { "\($0.displayName)（\(skipped.fileName)）" } ?? skipped.fileName
                    activeBatchItems.append(ImportReportItem(
                        kind: .failed,
                        displayTarget: target,
                        message: skipped.reason
                    ))
                    activeBatchSkippedOrFailedCount += 1
                }
            } else {
                activeBatchItems.append(ImportReportItem(
                    kind: .failed,
                    displayTarget: inspection.zipFileName,
                    message: errorDescription(error)
                ))
                activeBatchSkippedOrFailedCount += 1
            }
        } catch {
            activeBatchItems.append(ImportReportItem(
                kind: .failed,
                displayTarget: inspection.zipFileName,
                message: errorDescription(error)
            ))
            activeBatchSkippedOrFailedCount += 1
        }
    }

    private func commitFolderScheme(_ scheme: InfScheme, inspection: FolderInspection) {
        activeBatchTitle = "\(inspection.folderName) · \(scheme.name)"
        do {
            let outcome = try FolderPackImporter.importScheme(scheme, from: inspection)
            activeBatchWarnings.append(contentsOf: outcome.warnings)

            let commitItems = outcome.imported.map { parsed in
                PackEntryCommitItem(
                    role: parsed.role,
                    fileName: parsed.fileName,
                    data: parsed.data,
                    hash: CursorLibrary.hash(parsed.data)
                )
            }
            let summary = try library.addPackEntries(
                packName: outcome.packName,
                schemeName: outcome.schemeName,
                items: commitItems
            )

            for entry in summary.addedEntries {
                if let imported = try? makeImportedCursor(entry: entry) {
                    cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
                }
                let roleText = entry.role?.displayName ?? "光标"
                let applyNote = entry.isApplicableInMVP ? "可应用到系统箭头" : "已保存，MVP 暂不应用"
                activeBatchItems.append(ImportReportItem(
                    kind: .imported,
                    displayTarget: "\(roleText)（\(entry.fileName)）",
                    message: applyNote
                ))
                activeBatchSuccessCount += 1
                updatePreferredSelection(with: entry)
            }

            for kept in summary.keptEntries {
                let target = kept.role.map { "\($0.displayName)（\(kept.entry.fileName)）" } ?? kept.entry.fileName
                let detail = kept.upgradedToApplicable
                    ? "已保留现有条目与校准，并升级为可应用箭头"
                    : "已保留现有条目与校准"
                activeBatchItems.append(ImportReportItem(
                    kind: .keptExisting,
                    displayTarget: target,
                    message: detail
                ))
                activeBatchKeptCount += 1
                updatePreferredSelection(with: kept.entry)
            }

            for skipped in outcome.skipped {
                let target = skipped.role.map { "\($0.displayName)（\(skipped.fileName)）" } ?? skipped.fileName
                activeBatchItems.append(ImportReportItem(
                    kind: .skipped,
                    displayTarget: target,
                    message: skipped.reason
                ))
                activeBatchSkippedOrFailedCount += 1
            }
        } catch let error as FolderPackError {
            if case .noValidCursors(let skippedItems) = error {
                for skipped in skippedItems {
                    let target = skipped.role.map { "\($0.displayName)（\(skipped.fileName)）" } ?? skipped.fileName
                    activeBatchItems.append(ImportReportItem(
                        kind: .failed,
                        displayTarget: target,
                        message: skipped.reason
                    ))
                    activeBatchSkippedOrFailedCount += 1
                }
            } else {
                activeBatchItems.append(ImportReportItem(
                    kind: .failed,
                    displayTarget: inspection.folderName,
                    message: errorDescription(error)
                ))
                activeBatchSkippedOrFailedCount += 1
            }
        } catch {
            activeBatchItems.append(ImportReportItem(
                kind: .failed,
                displayTarget: inspection.folderName,
                message: errorDescription(error)
            ))
            activeBatchSkippedOrFailedCount += 1
        }
    }

    private func importSingleFileIntoBatch(_ url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let asset = try parseAsset(data)
            let hash = CursorLibrary.hash(data)

            if let existing = library.entry(matching: hash) {
                activeBatchItems.append(ImportReportItem(
                    kind: .keptExisting,
                    displayTarget: url.lastPathComponent,
                    message: "已保留现有条目与校准"
                ))
                activeBatchKeptCount += 1
                updatePreferredSelection(with: existing)
                return
            }

            let entry = try library.add(data: data, sourceURL: url, hash: hash)
            let imported = try makeImportedCursor(entry: entry)
            cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
            activeBatchItems.append(ImportReportItem(
                kind: .imported,
                displayTarget: url.lastPathComponent,
                message: summary(for: asset)
            ))
            activeBatchSuccessCount += 1
            updatePreferredSelection(with: entry)
        } catch {
            activeBatchItems.append(ImportReportItem(
                kind: .failed,
                displayTarget: url.lastPathComponent,
                message: errorDescription(error)
            ))
            activeBatchSkippedOrFailedCount += 1
        }
    }

    private func updatePreferredSelection(with entry: LibraryEntry) {
        if activeBatchPreferredEntry == nil {
            activeBatchPreferredEntry = entry
            return
        }
        if let current = activeBatchPreferredEntry, !current.isApplicableInMVP && entry.isApplicableInMVP {
            activeBatchPreferredEntry = entry
        }
    }

    private func finishActiveBatchImport() {
        isImporting = false
        canCancelImport = false
        activeImportTask = nil

        let totalEffective = activeBatchSuccessCount + activeBatchKeptCount
        let status: ImportReportStatus
        let nextStep: String?

        if totalEffective == 0 {
            status = .failed
            nextStep = "请检查文件格式是否为有效 .cur/.ani、确认文件夹根目录包含正确的 Install.inf，或确认 ZIP 未加密且包含有效光标后重试。"
        } else if activeBatchSkippedOrFailedCount > 0 || !activeBatchWarnings.isEmpty {
            status = .partialSuccess
            nextStep = nil
        } else {
            status = .success
            nextStep = nil
        }

        let isAllDuplicateZip = activeBatchSuccessCount == 0
            && activeBatchKeptCount > 0
            && !activeBatchDuplicateCopyBatches.isEmpty

        var summaryParts: [String] = []
        if activeBatchSuccessCount > 0 { summaryParts.append("新入库 \(activeBatchSuccessCount)") }
        if activeBatchKeptCount > 0 { summaryParts.append("保留现有 \(activeBatchKeptCount)") }
        if activeBatchSkippedOrFailedCount > 0 { summaryParts.append("跳过/失败 \(activeBatchSkippedOrFailedCount)") }
        let summaryLine: String
        if isAllDuplicateZip {
            summaryLine = "已导入过相同内容（已保留现有条目与校准，共 \(activeBatchKeptCount) 项）"
        } else {
            summaryLine = summaryParts.isEmpty ? "未导入任何条目" : summaryParts.joined(separator: " · ")
        }

        pendingDuplicateCopyBatches = isAllDuplicateZip ? activeBatchDuplicateCopyBatches : []

        importReport = ImportReport(
            status: status,
            sourceBadge: activeBatchSourceBadge,
            title: activeBatchTitle ?? "批量导入结果",
            summaryLine: summaryLine,
            items: activeBatchItems,
            warnings: activeBatchWarnings,
            nextStepSuggestion: nextStep,
            canImportDuplicateCopy: isAllDuplicateZip
        )

        if let preferred = activeBatchPreferredEntry {
            selectEntry(preferred)
        }
        resetActiveBatchState()
    }

    // MARK: - Lifecycle & CGS

    private func setupLifecycleObserver() {
        lifecycleObserver = SystemLifecycleObserver(
            onWake: { [weak self] in
                self?.handleSystemLifecycleEvent(reason: "睡眠唤醒")
            },
            onScreenParametersChanged: { [weak self] in
                self?.runHealthCheck()
                self?.handleSystemLifecycleEvent(reason: "显示器配置变化")
            },
            onAppDidBecomeActive: { [weak self] in
                guard let self else { return }
                self.loginItemManager.refreshStatus(expectedEnabled: self.sessionState.wantsLaunchAtLogin)
            }
        )
    }

    private func handleStartupSessionRecoveryIfNeeded() -> Bool {
        if let previousError = sessionState.lastFailureReason, !previousError.isEmpty {
            lifecycleNotice = previousError
            sessionState.lastFailureReason = nil
            sessionStore.save(sessionState)
        }

        guard sessionState.didExitUncleanlyWhileApplied else {
            return false
        }

        restoreSystemCursorSafely(clearPersistentSnapshot: true)
        crashRecoveredEntryID = sessionState.lastAppliedEntryID
        sessionState.activeSessionApplied = false
        sessionState.cleanExit = true
        sessionStore.save(sessionState)

        crashRecoveryNotice = "上次异常退出，已恢复系统光标。为保证安全未自动重新应用，请确认后手动启用。"
        return true
    }

    private func restorePreviousSessionOnStartup() {
        guard let lastID = sessionState.lastAppliedEntryID,
              let entry = library.entry(id: lastID) else {
            if let latest = library.entries.last {
                selectEntry(latest)
            }
            return
        }

        selectEntry(entry)
        guard sessionState.cleanExit, let loaded = item, loaded.isApplicableInMVP else { return }

        guard healthState.canApply else {
            lifecycleNotice = "当前系统环境暂不支持自动恢复上次光标，系统箭头保持默认。"
            return
        }

        if loaded.needsCalibration {
            lifecycleNotice = "上次使用的光标热点越界且未校准，未自动应用，请先校准后再启用。"
            return
        }

        apply(cursor: loaded, isAutomatic: true)
    }

    private func apply(cursor: ImportedCursor, isAutomatic: Bool) {
        duplicateRequest = nil
        retryWorkItem?.cancel()
        retryWorkItem = nil

        guard cursor.isApplicableInMVP else {
            errorMessage = "当前条目为“\(cursor.role?.displayName ?? "非箭头角色")”，已保存在本地库中可供试玩与校准，MVP 暂只支持应用常规选择（箭头）。"
            return
        }

        guard healthState.canApply else {
            errorMessage = healthState.noticeText ?? "当前系统不支持 CGS 光标替换，系统光标保持不变；你仍可导入、试玩与校准。"
            return
        }

        applyGeneration &+= 1
        let currentGeneration = applyGeneration
        let previousAppliedID = appliedItemID

        do {
            let expectation = try registerCursorToSystem(cursor)
            guard currentGeneration == applyGeneration else { return }

            appliedItemID = cursor.id
            appliedExpectation = expectation
            crashRecoveryNotice = nil
            crashRecoveredEntryID = nil
            sessionState.lastAppliedEntryID = cursor.id
            sessionState.activeSessionApplied = true
            sessionState.cleanExit = false
            sessionState.lastFailureReason = nil
            sessionStore.save(sessionState)
        } catch {
            guard currentGeneration == applyGeneration else { return }
            let message = errorDescription(error)
            if isAutomatic {
                restoreSystemCursorSafely(clearPersistentSnapshot: true)
                appliedItemID = nil
                appliedExpectation = nil
                sessionState.activeSessionApplied = false
                sessionState.cleanExit = true
                sessionState.lastFailureReason = "自动恢复上次光标失败，已保持系统默认光标：\(message)"
                sessionStore.save(sessionState)
                lifecycleNotice = sessionState.lastFailureReason
                return
            }

            if let previousAppliedID,
               let prevEntry = library.entry(id: previousAppliedID),
               let prevCursor = try? makeImportedCursor(entry: prevEntry),
               let restoredExpectation = try? registerCursorToSystem(prevCursor) {
                appliedItemID = previousAppliedID
                appliedExpectation = restoredExpectation
                errorMessage = "应用失败，已保持原自定义光标：\(message)"
            } else {
                restoreSystemCursorSafely(clearPersistentSnapshot: true)
                appliedItemID = nil
                appliedExpectation = nil
                sessionState.activeSessionApplied = false
                sessionState.cleanExit = true
                sessionStore.save(sessionState)
                errorMessage = "应用失败，已回退系统默认光标：\(message)"
            }
        }
    }

    private func registerCursorToSystem(_ cursor: ImportedCursor) throws -> AppliedCursorExpectation {
        let snapshotDir = sessionStore.snapshotDirectory
        switch cursor.asset {
        case .cur(let file):
            _ = try engine.apply(
                key: key,
                image: file.primary.image,
                hotspot: cursor.hotspot,
                snapshotDirectory: snapshotDir,
                keep: true
            )
            errorMessage = nil
            return AppliedCursorExpectation(
                entryID: cursor.id,
                size: CGSize(width: file.primary.width, height: file.primary.height),
                hotspot: cursor.hotspot,
                frameCount: 1
            )

        case .ani(let file):
            do {
                let sheet = try file.makeSpriteSheet()
                let extras = [engine.scaled(sheet.image, factor: 2)].compactMap { $0 }
                _ = try engine.apply(
                    key: key,
                    spriteSheet: sheet.image,
                    size: CGSize(width: file.width, height: file.height),
                    hotspot: cursor.hotspot,
                    frameCount: UInt(sheet.frameCount),
                    frameDuration: sheet.frameDuration,
                    additionalSheets: extras,
                    snapshotDirectory: snapshotDir,
                    keep: true
                )
                errorMessage = nil
                return AppliedCursorExpectation(
                    entryID: cursor.id,
                    size: CGSize(width: file.width, height: file.height),
                    hotspot: cursor.hotspot,
                    frameCount: UInt(sheet.frameCount)
                )
            } catch {
                _ = try engine.apply(
                    key: key,
                    image: file.frames[0].image,
                    hotspot: cursor.hotspot,
                    snapshotDirectory: snapshotDir,
                    keep: true
                )
                errorMessage = "动画注册失败，已改用第一帧静态显示：\(errorDescription(error))"
                return AppliedCursorExpectation(
                    entryID: cursor.id,
                    size: CGSize(width: file.frames[0].image.width, height: file.frames[0].image.height),
                    hotspot: cursor.hotspot,
                    frameCount: 1
                )
            }
        }
    }

    private func handleSystemLifecycleEvent(reason: String) {
        guard let appliedID = appliedItemID,
              let expectation = appliedExpectation else {
            return
        }

        let currentGeneration = applyGeneration
        if engine.matchesCurrentCursor(
            key: key,
            expectedSize: expectation.size,
            expectedHotspot: expectation.hotspot,
            expectedFrameCount: expectation.frameCount
        ) {
            return
        }

        attemptReapplyAfterSystemEvent(
            entryID: appliedID,
            reason: reason,
            generation: currentGeneration,
            allowRetry: true
        )
    }

    private func attemptReapplyAfterSystemEvent(
        entryID: UUID,
        reason: String,
        generation: UInt64,
        allowRetry: Bool
    ) {
        guard generation == applyGeneration, appliedItemID == entryID else { return }

        guard let entry = library.entry(id: entryID),
              let cursor = try? makeImportedCursor(entry: entry) else {
            fallbackAfterSystemEventFailure(reason: reason, detail: "库中找不到已应用的光标文件")
            return
        }

        do {
            let newExpectation = try registerCursorToSystem(cursor)
            guard generation == applyGeneration else { return }
            appliedExpectation = newExpectation
        } catch {
            guard generation == applyGeneration else { return }
            if allowRetry {
                retryWorkItem?.cancel()
                let workItem = DispatchWorkItem { [weak self] in
                    self?.attemptReapplyAfterSystemEvent(
                        entryID: entryID,
                        reason: reason,
                        generation: generation,
                        allowRetry: false
                    )
                }
                retryWorkItem = workItem
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: workItem)
            } else {
                fallbackAfterSystemEventFailure(reason: reason, detail: errorDescription(error))
            }
        }
    }

    private func fallbackAfterSystemEventFailure(reason: String, detail: String) {
        restoreSystemCursorSafely(clearPersistentSnapshot: true)
        appliedItemID = nil
        appliedExpectation = nil
        sessionState.activeSessionApplied = false
        sessionState.cleanExit = true
        sessionState.lastFailureReason = "\(reason)后重应用失败，已自动回退系统默认光标：\(detail)"
        sessionStore.save(sessionState)
        lifecycleNotice = sessionState.lastFailureReason
    }

    private func restoreSystemCursorSafely(clearPersistentSnapshot: Bool) {
        let snapshotDir = sessionStore.snapshotDirectory
        if engine.hasValidSnapshot(at: snapshotDir, key: key) {
            do {
                try engine.restore(keys: [key], from: snapshotDir)
            } catch {
                engine.fallbackToSystemArrow(key: key)
            }
        } else {
            engine.fallbackToSystemArrow(key: key)
        }
        if clearPersistentSnapshot {
            sessionStore.clearSnapshot()
        }
    }

    private func evaluateDisplayConfiguration() -> (summary: String, notice: String?) {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            return ("无活动显示器", "未检测到活动显示器配置，当前环境未测试。")
        }

        let scales = screens.map { Int(($0.backingScaleFactor * 10).rounded()) }
        let scaleLabels = screens.map { screen -> String in
            let factor = screen.backingScaleFactor
            if factor == floor(factor) {
                return "\(Int(factor))x"
            }
            return String(format: "%.1fx", factor)
        }
        let summary = "\(screens.count) 台显示器（\(scaleLabels.joined(separator: " + "))）"

        let hasMirroredDisplay = screens.contains { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
                return false
            }
            return CGDisplayIsInMirrorSet(id) != 0
        }
        let hasUnusualScale = scales.contains { $0 != 10 && $0 != 20 }

        if hasMirroredDisplay {
            return (summary, "当前检测到镜像显示器配置，尚未在支持矩阵内验证，如遇偏移可随时一键恢复。")
        }
        if hasUnusualScale {
            return (summary, "当前显示器缩放倍率（\(scaleLabels.joined(separator: " / "))）尚未在支持矩阵内验证。")
        }
        return (summary, nil)
    }

    private func importSingleFile(_ url: URL, promptOnDuplicate: Bool) -> ImportedCursor? {
        do {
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
                        message: "已存在相同内容，默认保留现有条目与校准",
                        isError: false
                    ))
                } else {
                    results.append(ImportResult(
                        fileName: url.lastPathComponent,
                        message: "已保留现有条目与校准",
                        isError: false
                    ))
                }
                return try makeImportedCursor(entry: existing)
            }

            let entry = try library.add(data: data, sourceURL: url, hash: hash)
            let imported = try makeImportedCursor(entry: entry)
            cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
            results.append(ImportResult(
                fileName: url.lastPathComponent,
                message: summary(for: asset),
                isError: false
            ))
            return imported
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
            needsCalibration: needsCalibration,
            packName: entry.packName,
            schemeName: entry.schemeName,
            role: entry.role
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

    private func refreshSummaries() {
        for entry in library.entries where summaries[entry.id] == nil {
            if let imported = try? makeImportedCursor(entry: entry) {
                cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
            }
        }
    }

    private func cacheSummary(for entry: LibraryEntry, asset: CursorAsset, needsCalibration: Bool) {
        summaries[entry.id] = makeSummary(asset: asset, needsCalibration: needsCalibration)
    }

    private func makeSummary(asset: CursorAsset, needsCalibration: Bool) -> LibraryEntrySummary {
        let thumbnail = NSImage(
            cgImage: asset.primaryImage,
            size: NSSize(width: asset.width, height: asset.height)
        )
        return LibraryEntrySummary(
            thumbnail: thumbnail,
            isAnimated: asset.isAnimated,
            width: asset.width,
            height: asset.height,
            frameCount: asset.frameCount,
            needsCalibration: needsCalibration
        )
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
