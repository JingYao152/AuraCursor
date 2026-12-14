import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum CursorAsset {
    case cur(CurFile)
    case ani(AniFile)
    case svg(SvgFile, logicalSize: Int, rendered: SvgMultiScaleImages)

    var isAnimated: Bool {
        if case .ani = self { return true }
        return false
    }

    var isVector: Bool {
        if case .svg = self { return true }
        return false
    }

    var primaryImage: CGImage {
        switch self {
        case .cur(let file): return file.multiScaleRepresentations().base.image
        case .ani(let file): return file.frames[0].image
        case .svg(_, _, let rendered): return rendered.image2x
        }
    }

    var width: Int {
        switch self {
        case .cur(let file): return file.multiScaleRepresentations().base.width
        case .ani(let file): return file.width
        case .svg(_, _, let rendered): return Int(rendered.logicalSize.width)
        }
    }

    var height: Int {
        switch self {
        case .cur(let file): return file.multiScaleRepresentations().base.height
        case .ani(let file): return file.height
        case .svg(_, _, let rendered): return Int(rendered.logicalSize.height)
        }
    }

    var frameCount: Int {
        switch self {
        case .cur, .svg: return 1
        case .ani(let file): return file.frameCount
        }
    }

    var frameDelays: [TimeInterval] {
        switch self {
        case .cur, .svg: return []
        case .ani(let file): return file.frames.map(\.delay)
        }
    }

    var totalDuration: TimeInterval {
        switch self {
        case .cur, .svg: return 0
        case .ani(let file): return file.totalDuration
        }
    }

    var defaultHotspot: CGPoint {
        switch self {
        case .cur(let file): return file.multiScaleRepresentations().base.hotspot
        case .ani(let file): return file.hotspot
        case .svg(let file, let logicalSize, _): return file.defaultHotspot(for: logicalSize)
        }
    }

    var needsCalibration: Bool {
        switch self {
        case .cur(let file): return file.multiScaleRepresentations().base.needsCalibration
        case .ani(let file): return file.needsCalibration
        case .svg: return false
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

    var svgFile: SvgFile? {
        if case .svg(let file, _, _) = self { return file }
        return nil
    }

    var svgLogicalSize: Int? {
        if case .svg(_, let logicalSize, _) = self { return logicalSize }
        return nil
    }

    var multiScaleBadge: String? {
        switch self {
        case .svg:
            return AuraL10n.controller("controller.multiscale.vector_123x")
        case .cur(let file):
            let rep = file.multiScaleRepresentations()
            if rep.hasNativeMultiScale {
                return rep.nativeAdditionalImages.count >= 2
                    ? AuraL10n.controller("controller.multiscale.multi_123x")
                    : AuraL10n.controller("controller.multiscale.multi_12x")
            }
            return max(rep.base.width, rep.base.height) <= 64
                ? AuraL10n.controller("controller.multiscale.multi_2x")
                : nil
        case .ani:
            return nil
        }
    }

    func makeMultiRepNSImage(mirrored: Bool = false, visualEffect: CursorVisualEffect = .none) -> NSImage {
        func transform(_ cg: CGImage) -> CGImage {
            let styled = CursorVisualEffect.apply(visualEffect, to: cg, frameCount: 1) ?? cg
            return mirrored ? (CursorMirrorTransform.flipHorizontally(styled) ?? styled) : styled
        }
        switch self {
        case .svg(_, _, let rendered):
            let size = NSSize(width: rendered.logicalSize.width, height: rendered.logicalSize.height)
            let nsImage = NSImage(size: size)
            for cg in [rendered.image1x, rendered.image2x, rendered.image3x] {
                let rep = NSBitmapImageRep(cgImage: transform(cg))
                rep.size = size
                nsImage.addRepresentation(rep)
            }
            return nsImage
        case .cur(let file):
            let multi = file.multiScaleRepresentations()
            let size = NSSize(width: multi.base.width, height: multi.base.height)
            let nsImage = NSImage(size: size)
            for cg in [multi.base.image] + multi.nativeAdditionalImages {
                let rep = NSBitmapImageRep(cgImage: transform(cg))
                rep.size = size
                nsImage.addRepresentation(rep)
            }
            return nsImage
        case .ani:
            return NSImage(cgImage: transform(primaryImage), size: NSSize(width: width, height: height))
        }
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
            return AuraL10n.controller("controller.health.short.ready")
        case .readyWithNotice:
            return AuraL10n.controller("controller.health.short.notice")
        case .unavailable:
            return AuraL10n.controller("controller.health.short.unavailable")
        }
    }
}

struct LibraryEntrySummary {
    let thumbnail: NSImage
    let isAnimated: Bool
    let isVector: Bool
    let width: Int
    let height: Int
    let frameCount: Int
    let needsCalibration: Bool
}

struct RoleEngineCapability: Equatable {
    let role: CursorRole
    let key: String
    let isReadable: Bool
    let errorMessage: String?
}

struct PendingPackApplyConfirmation: Identifiable {
    let id = UUID()
    let packName: String
    let validEntries: [(role: CursorRole, entry: LibraryEntry)]
    let uncalibratedEntries: [(role: CursorRole, entry: LibraryEntry)]
    let unreadableEntries: [(role: CursorRole, entry: LibraryEntry)]
}

struct ImportedCursor: Identifiable {
    let id: UUID
    let url: URL
    let displayName: String
    let byteCount: Int
    let asset: CursorAsset
    let hotspot: CGPoint
    let needsCalibration: Bool
    let packID: UUID?
    let packName: String?
    let schemeName: String?
    let role: CursorRole?
    var animationSpeed: Double = 1.0
    var visualEffect: CursorVisualEffect = .none

    var targetRole: CursorRole {
        role ?? .arrow
    }

    var isApplicableInMVP: Bool {
        role?.isSystemApplicable ?? true
    }
}

struct ImportResult: Identifiable {
    let id = UUID()
    let fileName: String
    let message: String
    let isError: Bool
    let isDuplicatePrompt: Bool

    init(fileName: String, message: String, isError: Bool, isDuplicatePrompt: Bool = false) {
        self.fileName = fileName
        self.message = message
        self.isError = isError
        self.isDuplicatePrompt = isDuplicatePrompt
    }
}

enum BatchSourceKind: String {
    case batch = "batch"
    case zip = "zip"
}

enum BatchRecordedSource: Hashable {
    case zip
    case cape
    case xcursor
    case folder
    case singleFile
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
        case .imported: return AuraL10n.controller("controller.import.kind.imported")
        case .keptExisting: return AuraL10n.controller("controller.import.kind.kept_existing")
        case .skipped: return AuraL10n.controller("controller.import.kind.skipped")
        case .failed: return AuraL10n.controller("controller.import.kind.failed")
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

struct AppliedCursorExpectation {
    let role: CursorRole
    let key: String
    let entryID: UUID
    let size: CGSize
    let hotspot: CGPoint
    let frameCount: UInt
}

private enum SingleApplyOutcome {
    case applied(warning: String?)
    case failed(String)
    case stale
}

private enum SystemLifecycleEventReason {
    case wake
    case screenParametersChanged

    var logKey: String {
        switch self {
        case .wake: return "wake"
        case .screenParametersChanged: return "screen_parameters_changed"
        }
    }

    var localizedLabel: String {
        switch self {
        case .wake:
            return AuraL10n.controller("controller.lifecycle.reason.wake")
        case .screenParametersChanged:
            return AuraL10n.controller("controller.lifecycle.reason.display_changed")
        }
    }
}

@MainActor
final class CursorController: ObservableObject {
    static let shared = CursorController()

    @Published var item: ImportedCursor?
    @Published var errorMessage: String?
    @Published var isTargeted = false
    @Published var appliedEntryIDsByRole: [CursorRole: UUID] = [:]
    @Published private(set) var roleCapabilities: [CursorRole: RoleEngineCapability] = [:]
    @Published var pendingPackApplyConfirmation: PendingPackApplyConfirmation?
    @Published private(set) var results: [ImportResult] = []
    @Published private(set) var duplicateRequest: DuplicateRequest?
    @Published private(set) var summaries: [UUID: LibraryEntrySummary] = [:]
    @Published var isCalibrating = false

    @Published private(set) var isImporting = false
    @Published private(set) var canCancelImport = false
    @Published var pendingSchemeSelection: PendingSchemeSelection?
    @Published private(set) var importReport: ImportReport?

    @Published private(set) var healthState: EngineHealthState = .unavailable(reason: "")
    @Published var crashRecoveryNotice: String?
    @Published var lifecycleNotice: String?
    @Published var isConfirmingReset = false
    @Published var isShowingFirstLaunchDisclosure = false
    @Published var isFirstLaunchDisclosureMandatory = false
    @Published var appRuleConfig: AppCursorRuleConfig = .default
    @Published var activeAppRule: AppCursorRule?
    @Published var isShowingAppRules = false
    @Published var isShowingGlobalHotkeys = false
    @Published var hotkeyRegistrationResult: GlobalHotkeyManager.RegistrationResult = .inactive
    @Published var preferences: AuraPreferences = .default
    @Published var savedSchemes: [SavedCursorScheme] = []
    @Published var lastBatchVisualEffectUndoSnapshot: [UUID: CursorVisualEffect?]?
    @Published var activeSavedSchemeID: UUID?
    @Published var previousSavedSchemeID: UUID?
    @Published var accessibilityPointerConflict: AccessibilityPointerConflict?
    @Published var currentCursorScale: Float = 1.0

    let library = CursorLibrary()
    let loginItemManager = LoginItemManager()
    let sessionStore = CursorSessionStore()
    let appRuleStore = AppCursorRuleStore()
    let preferencesStore = AuraPreferencesStore()
    let savedSchemeStore = SavedSchemeStore()
    let diagnosticLogger = DiagnosticLogger()
    var sessionState: CursorSessionState = .empty
    var baselineEntriesByRole: [CursorRole: UUID] = [:]
    var pendingBaselineRestoreAfterHealthRecovery = false

    let engine = CursorEngine()
    var appliedExpectationsByRole: [CursorRole: AppliedCursorExpectation] = [:]
    var applyGeneration: UInt64 = 0
    private var lifecycleObserver: SystemLifecycleObserver?
    var hotkeyManager: GlobalHotkeyManager?
    var retryWorkItem: DispatchWorkItem?
    private var crashRecoveredEntriesByRole: [CursorRole: UUID] = [:]
    private var activeImportTask: Task<Void, Never>?

    // 混合导入批次累积状态（遇到多方案文件夹/ZIP 暂停等待用户选择时暂存）
    var activeBatchItems: [ImportReportItem] = []
    var activeBatchWarnings: [String] = []
    var activeBatchSuccessCount = 0
    var activeBatchKeptCount = 0
    var activeBatchSkippedOrFailedCount = 0
    var activeBatchTitle: String?
    var activeBatchSourceBadge: String?
    var activeBatchSourceKind: BatchSourceKind = .batch
    var activeBatchRecordedSources: Set<BatchRecordedSource> = []
    var activeBatchPreferredEntry: LibraryEntry?
    var activeBatchAddedEntries: [LibraryEntry] = []
    private var activeBatchDuplicateCopyBatches: [(packName: String, schemeName: String?, items: [PackEntryCommitItem])] = []
    private var pendingDuplicateCopyBatches: [(packName: String, schemeName: String?, items: [PackEntryCommitItem])] = []

    var appliedItemID: UUID? {
        CursorRole.systemApplicableRoles.compactMap { appliedEntryIDsByRole[$0] }.first
    }

    var hasAnyAppliedCursor: Bool {
        !appliedEntryIDsByRole.isEmpty
    }

    var appliedRolesOrdered: [CursorRole] {
        CursorRole.systemApplicableRoles.filter { appliedEntryIDsByRole[$0] != nil }
    }

    var isCurrentItemApplied: Bool {
        guard let item else { return false }
        return appliedEntryIDsByRole[item.targetRole] == item.id
    }

    var appliedDisplayName: String? {
        appliedItemID.flatMap { library.entry(id: $0)?.fileName }
    }

    func appliedDisplayName(for role: CursorRole) -> String? {
        appliedEntryIDsByRole[role].flatMap { library.entry(id: $0)?.fileName }
    }

    func appliedRole(for entry: LibraryEntry) -> CursorRole? {
        for role in CursorRole.systemApplicableRoles {
            if appliedEntryIDsByRole[role] == entry.id {
                return role
            }
        }
        return nil
    }

    func canApply(role: CursorRole) -> Bool {
        healthState.canApply && role.isSystemApplicable && (roleCapabilities[role]?.isReadable ?? false)
    }

    func capabilityNotice(for role: CursorRole) -> String? {
        guard healthState.canApply, role.isSystemApplicable else { return nil }
        guard let cap = roleCapabilities[role], !cap.isReadable else { return nil }
        return AuraL10n.controller("controller.health.role_unsupported", role.displayName, cap.key)
    }

    func applicablePackEntries(for cursor: ImportedCursor) -> [(role: CursorRole, entry: LibraryEntry)] {
        guard let packID = cursor.packID else { return [] }
        let samePack = library.entries.filter { $0.packID == packID }
        var result: [(role: CursorRole, entry: LibraryEntry)] = []
        for role in CursorRole.systemApplicableRoles {
            if let match = samePack.first(where: { $0.role == role }) {
                result.append((role: role, entry: match))
            }
        }
        return result
    }

    func corePackEntries(for cursor: ImportedCursor) -> [(role: CursorRole, entry: LibraryEntry)] {
        applicablePackEntries(for: cursor)
    }

    var canReapplyAfterCrash: Bool {
        guard healthState.canApply, !crashRecoveredEntriesByRole.isEmpty else { return false }
        return crashRecoveredEntriesByRole.values.contains { library.entry(id: $0) != nil }
    }

    private init() {
        ZipPackImporter.cleanupStaleTemporaryDirectories()
        refreshSummaries()
        sessionState = sessionStore.load()
        appRuleConfig = appRuleStore.load()
        preferences = preferencesStore.load()
        syncLocalizationContext()
        healthState = .unavailable(reason: AuraL10n.controller("controller.health.checking"))
        let loadedSchemes = savedSchemeStore.load()
        let sanitizedSchemes = SavedSchemeStore.sanitizeHotkeys(
            in: loadedSchemes,
            reservedShortcuts: [preferences.emergencyRestoreHotkey, preferences.cycleSchemeHotkey]
        )
        savedSchemes = sanitizedSchemes.schemes
        if sanitizedSchemes.changed {
            savedSchemeStore.save(savedSchemes)
        }
        currentCursorScale = CursorScaleBounds.clamp(engine.currentCursorScale())
        loginItemManager.refreshStatus(expectedEnabled: sessionState.wantsLaunchAtLogin)
        runHealthCheck()
        hotkeyManager = GlobalHotkeyManager(
            onEmergencyRestore: { [weak self] in
                guard let self else { return }
                self.restore()
                let label = self.preferences.emergencyRestoreHotkey.displayString
                self.lifecycleNotice = AuraL10n.controller("controller.hotkey.emergency_restored", label)
            },
            onCycleScheme: { [weak self] in
                self?.cycleToNextSavedScheme()
            },
            onApplyScheme: { [weak self] schemeID in
                self?.applySavedScheme(id: schemeID)
            }
        )
        hotkeyRegistrationResult = hotkeyManager?.apply(
            enabled: preferences.globalHotkeysEnabled,
            bindings: currentHotkeyBindings
        ) ?? .inactive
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

        diagnosticLogger.log(
            kind: .appLaunch,
            status: recoveredFromCrash ? "crash_recovered" : "ok",
            count: library.entries.count,
            detail: healthState.shortLabel
        )

        if !openURLs.isEmpty {
            let shouldApplyAfterImport = arguments.contains("--apply")
            importFiles(openURLs, promptOnDuplicate: !shouldApplyAfterImport) { [weak self] in
                guard let self else { return }
                if shouldApplyAfterImport {
                    self.apply()
                }
                self.scheduleStartupFrontmostAppEvaluation()
            }
        } else {
            if sessionState.hasAcknowledgedFirstLaunchDisclosure != true {
                isFirstLaunchDisclosureMandatory = true
                isShowingFirstLaunchDisclosure = true
            }
            if !recoveredFromCrash {
                restorePreviousSessionOnStartup()
            } else if let firstCrashed = CursorRole.systemApplicableRoles.compactMap({ crashRecoveredEntriesByRole[$0] }).first,
                      let entry = library.entry(id: firstCrashed) {
                selectEntry(entry)
            } else if let latest = library.entries.last {
                selectEntry(latest)
            }
        }
    }

    func runHealthCheck() {
        refreshAccessibilityPointerConflict()
        currentCursorScale = CursorScaleBounds.clamp(engine.currentCursorScale())
        let osVersion = ProcessInfo.processInfo.operatingSystemVersion
        let osVersionString = ProcessInfo.processInfo.operatingSystemVersionString
        let displayEval = evaluateDisplayConfiguration()

        if osVersion.majorVersion < 15 {
            roleCapabilities = [:]
            let osVerText = "\(osVersion.majorVersion).\(osVersion.minorVersion)"
            let reason = AuraL10n.controller("controller.health.os_unsupported", osVerText)
            healthState = .unavailable(reason: reason)
            diagnosticLogger.log(
                kind: .healthCheck,
                status: "unavailable",
                detail: reason,
                metadata: ["osVersion": osVersionString, "readableRoles": ""]
            )
            return
        }

        var probed: [CursorRole: RoleEngineCapability] = [:]
        for role in CursorRole.systemApplicableRoles {
            guard let spec = role.cgsKeySpec else { continue }
            let result = engine.probeRoleKey(primary: spec.primary, sVariant: spec.sVariant)
            probed[role] = RoleEngineCapability(
                role: role,
                key: result.key,
                isReadable: result.isReadable,
                errorMessage: result.errorMessage
            )
        }
        roleCapabilities = probed

        let anyReadable = roleCapabilities.values.contains { $0.isReadable }
        guard anyReadable else {
            let detail = probed[.arrow]?.errorMessage ?? AuraL10n.controller("controller.health.probe_failed_detail")
            healthState = .unavailable(
                reason: AuraL10n.controller("controller.health.cgs_unavailable", detail)
            )
            diagnosticLogger.log(
                kind: .healthCheck,
                status: "unavailable",
                detail: detail,
                metadata: ["osVersion": osVersionString, "readableRoles": ""]
            )
            return
        }

        var notices: [String] = []
        if osVersion.majorVersion != 15 {
            notices.append(AuraL10n.controller("controller.health.os_untested", String(osVersion.majorVersion)))
        }
        if let displayNotice = displayEval.notice {
            notices.append(displayNotice)
        }

        if notices.isEmpty {
            healthState = .ready(osVersion: osVersionString, displaySummary: displayEval.summary)
        } else {
            healthState = .readyWithNotice(
                osVersion: osVersionString,
                displaySummary: displayEval.summary,
                notice: notices.joined(separator: " ")
            )
        }
        let readableRoles = CursorRole.systemApplicableRoles.filter { roleCapabilities[$0]?.isReadable == true }.map(\.rawValue).joined(separator: ",")
        diagnosticLogger.log(
            kind: .healthCheck,
            status: healthState.shortLabel,
            detail: displayEval.summary,
            metadata: ["readableRoles": readableRoles]
        )

        if pendingBaselineRestoreAfterHealthRecovery && healthState.canApply && activeAppRule == nil {
            pendingBaselineRestoreAfterHealthRecovery = false
            restoreBaselineRolesAfterOverride(reason: "health_recovered")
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
        let entriesToRestore = crashRecoveredEntriesByRole
        crashRecoveryNotice = nil
        crashRecoveredEntriesByRole = [:]
        guard !entriesToRestore.isEmpty else { return }

        var appliedRoles: [String] = []
        var failureDetails: [String] = []
        var warnings: [String] = []
        var selectedAny = false
        for role in CursorRole.systemApplicableRoles {
            guard let id = entriesToRestore[role] else { continue }
            guard let entry = library.entry(id: id),
                  let cursor = try? makeImportedCursor(entry: entry) else {
                failureDetails.append(
                    AuraL10n.controller(
                        "controller.format.role_detail",
                        role.displayName,
                        AuraL10n.controller("controller.crash_recovery.missing_entry")
                    )
                )
                continue
            }
            if !selectedAny {
                selectEntry(entry)
                selectedAny = true
            }
            switch apply(cursor: cursor, targetRole: role, isAutomatic: false, refreshImmediately: false, manageUIState: false) {
            case .applied(let warning):
                appliedRoles.append(role.shortBadgeName)
                if let warning {
                    warnings.append(AuraL10n.controller("controller.format.role_detail", role.shortBadgeName, warning))
                }
            case .failed(let detail):
                failureDetails.append(detail)
            case .stale:
                break
            }
        }
        if !appliedRoles.isEmpty {
            engine.refreshCursor()
        }
        let combinedErrors = failureDetails + warnings
        errorMessage = combinedErrors.isEmpty
            ? nil
            : combinedErrors.joined(separator: AuraL10n.controller("controller.separator.clause"))
        if !appliedRoles.isEmpty {
            let joined = appliedRoles.joined(separator: AuraL10n.controller("controller.separator.list"))
            lifecycleNotice = AuraL10n.controller("controller.crash_recovery.reapplied", joined)
        }
    }

    func dismissCrashRecoveryNotice() {
        crashRecoveryNotice = nil
        crashRecoveredEntriesByRole = [:]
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

        restoreAllSystemCursorsSafely(clearPersistentSnapshot: true)
        restoreOriginalCursorScaleIfNeeded(saveSession: false)
        loginItemManager.unregisterIfNeeded()

        sessionState = .empty
        sessionStore.clearAll()
        appliedEntryIDsByRole = [:]
        baselineEntriesByRole = [:]
        activeAppRule = nil
        appliedExpectationsByRole = [:]
        crashRecoveryNotice = nil
        crashRecoveredEntriesByRole = [:]
        errorMessage = nil
        diagnosticLogger.log(kind: .resetAll, status: "ok", detail: "reset all cursors and session state")
        lifecycleNotice = AuraL10n.controller("controller.reset_all.done")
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

    func importFiles(_ urls: [URL], promptOnDuplicate: Bool = true, onComplete: (() -> Void)? = nil) {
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
            await self?.processImportQueueAsync(
                urls,
                singleInputBatch: singleInput,
                promptOnDuplicate: promptOnDuplicate
            )
            guard !Task.isCancelled, let self else { return }
            if self.pendingSchemeSelection == nil && self.duplicateRequest == nil {
                onComplete?()
            }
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
        lifecycleNotice = AuraL10n.controller("controller.import.cancelled")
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
            message: AuraL10n.controller("controller.import.scheme_selection_cancelled")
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
        let title = importReport?.title ?? AuraL10n.controller("controller.import.duplicate_copy_default_title")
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
                    let target = entry.role.map {
                        AuraL10n.controller("controller.format.role_file", $0.displayName, entry.fileName)
                    } ?? entry.fileName
                    reportItems.append(ImportReportItem(
                        kind: .imported,
                        displayTarget: target,
                        message: AuraL10n.controller("controller.import.duplicate_copy_item_message")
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
        let summaryKey = addedCount == 1
            ? "controller.import.duplicate_copy_summary.one"
            : "controller.import.duplicate_copy_summary.other"
        importReport = ImportReport(
            status: addedCount > 0 ? .success : .failed,
            sourceBadge: badge,
            title: title,
            summaryLine: AuraL10n.controller(summaryKey, addedCount),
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
            message: AuraL10n.controller("controller.import.kept_existing"),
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
                message: AuraL10n.controller("controller.import.duplicate_copy_item_message"),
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
            diagnosticLogger.log(
                kind: .hotspotCalibrate,
                role: item.targetRole.rawValue,
                status: "ok",
                detail: "hotspot=(\(Int(hotspot.x)),\(Int(hotspot.y)))"
            )
            isCalibrating = false
            errorMessage = nil
            if wasApplied {
                apply()
            }
        } catch {
            errorMessage = errorDescription(error)
        }
    }

    func updateLogicalSize(_ newSize: Int) {
        guard let item, case .svg(let svg, let oldSize, _) = item.asset else { return }
        let clamped = SvgFile.clampedLogicalSize(newSize)
        guard clamped != oldSize else { return }
        let wasApplied = isCurrentItemApplied
        do {
            let existingEntry = library.entry(id: item.id)
            var scaledHotspot: CGPoint? = nil
            if existingEntry?.hotspotX != nil && existingEntry?.hotspotY != nil {
                let oldDims = svg.logicalDimensions(for: oldSize)
                let newDims = svg.logicalDimensions(for: clamped)
                let hx = min(max(0, (item.hotspot.x / max(1, oldDims.width) * newDims.width).rounded()), max(0, newDims.width - 1))
                let hy = min(max(0, (item.hotspot.y / max(1, oldDims.height) * newDims.height).rounded()), max(0, newDims.height - 1))
                scaledHotspot = CGPoint(x: hx, y: hy)
            }
            guard let entry = try library.updateLogicalSize(id: item.id, logicalSize: clamped, scaledHotspot: scaledHotspot) else {
                return
            }
            let updated = try makeImportedCursor(entry: entry)
            self.item = updated
            cacheSummary(for: entry, asset: updated.asset, needsCalibration: updated.needsCalibration)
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
            for role in CursorRole.systemApplicableRoles where appliedEntryIDsByRole[role] == entry.id {
                restore(role: role)
            }
            baselineEntriesByRole = baselineEntriesByRole.filter { $0.value != entry.id }
            var savedRoles = sessionState.resolvedEntriesByRole
            let hadInSession = savedRoles.values.contains(entry.id)
            if hadInSession {
                savedRoles = savedRoles.filter { $0.value != entry.id }
                sessionState.setAppliedEntries(savedRoles)
                sessionStore.save(sessionState)
            }
            try library.remove(id: entry.id)
            summaries.removeValue(forKey: entry.id)
            if duplicateRequest?.existing.id == entry.id {
                duplicateRequest = nil
            }
            crashRecoveredEntriesByRole = crashRecoveredEntriesByRole.filter { $0.value != entry.id }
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
        _ = apply(cursor: item, targetRole: item.targetRole, isAutomatic: false, refreshImmediately: true, manageUIState: true)
    }

    func applyPackCoreRoles() {
        guard let item else { return }
        let candidates = applicablePackEntries(for: item).filter { canApply(role: $0.role) }
        guard !candidates.isEmpty else {
            errorMessage = AuraL10n.controller("controller.pack_apply.no_applicable")
            return
        }

        var validEntries: [(role: CursorRole, entry: LibraryEntry)] = []
        var uncalibratedEntries: [(role: CursorRole, entry: LibraryEntry)] = []
        var unreadableEntries: [(role: CursorRole, entry: LibraryEntry)] = []
        for pair in candidates {
            if let loaded = try? makeImportedCursor(entry: pair.entry) {
                if loaded.needsCalibration {
                    uncalibratedEntries.append(pair)
                } else {
                    validEntries.append(pair)
                }
            } else {
                unreadableEntries.append(pair)
            }
        }

        if validEntries.isEmpty && uncalibratedEntries.isEmpty {
            let names = unreadableEntries
                .map { $0.role.shortBadgeName }
                .joined(separator: AuraL10n.controller("controller.separator.list"))
            errorMessage = AuraL10n.controller("controller.pack_apply.all_unreadable", names)
            return
        }

        if !uncalibratedEntries.isEmpty {
            pendingPackApplyConfirmation = PendingPackApplyConfirmation(
                packName: item.packName ?? item.displayName,
                validEntries: validEntries,
                uncalibratedEntries: uncalibratedEntries,
                unreadableEntries: unreadableEntries
            )
            return
        }

        applyPackBatch(validEntries, skippedUncalibrated: [], unreadableEntries: unreadableEntries)
    }

    func executePackCoreRolesApply(includeUncalibrated: Bool) {
        guard let pending = pendingPackApplyConfirmation else { return }
        pendingPackApplyConfirmation = nil
        if includeUncalibrated {
            applyPackBatch(
                pending.validEntries + pending.uncalibratedEntries,
                skippedUncalibrated: [],
                unreadableEntries: pending.unreadableEntries
            )
        } else {
            applyPackBatch(
                pending.validEntries,
                skippedUncalibrated: pending.uncalibratedEntries,
                unreadableEntries: pending.unreadableEntries
            )
        }
    }

    private func applyPackBatch(
        _ targets: [(role: CursorRole, entry: LibraryEntry)],
        skippedUncalibrated: [(role: CursorRole, entry: LibraryEntry)],
        unreadableEntries: [(role: CursorRole, entry: LibraryEntry)] = []
    ) {
        var appliedRoles: [String] = []
        var failedRoles: [String] = unreadableEntries.map { $0.role.shortBadgeName }
        let unreadableText = AuraL10n.controller("controller.pack_apply.entry_unreadable")
        var failureDetails: [String] = unreadableEntries.map {
            AuraL10n.controller("controller.format.role_detail", $0.role.displayName, unreadableText)
        }
        var warnings: [String] = []

        for pair in targets {
            guard let loaded = try? makeImportedCursor(entry: pair.entry) else {
                failedRoles.append(pair.role.shortBadgeName)
                failureDetails.append(
                    AuraL10n.controller("controller.format.role_detail", pair.role.displayName, unreadableText)
                )
                continue
            }
            switch apply(cursor: loaded, targetRole: pair.role, isAutomatic: false, refreshImmediately: false, manageUIState: false) {
            case .applied(let warning):
                appliedRoles.append(pair.role.shortBadgeName)
                if let warning {
                    warnings.append(AuraL10n.controller("controller.format.role_detail", pair.role.shortBadgeName, warning))
                }
            case .failed(let detail):
                failedRoles.append(pair.role.shortBadgeName)
                failureDetails.append(detail)
            case .stale:
                break
            }
        }
        if !appliedRoles.isEmpty {
            engine.refreshCursor()
        }

        let clauseSep = AuraL10n.controller("controller.separator.clause")
        let sentenceSep = AuraL10n.controller("controller.separator.sentence_join")
        let listSep = AuraL10n.controller("controller.separator.list")
        let combinedErrors = failureDetails + warnings
        errorMessage = combinedErrors.isEmpty ? nil : combinedErrors.joined(separator: clauseSep)

        var parts: [String] = []
        if !appliedRoles.isEmpty {
            parts.append(AuraL10n.controller("controller.pack_apply.part_applied", appliedRoles.joined(separator: listSep)))
        }
        if !skippedUncalibrated.isEmpty {
            let skippedNames = skippedUncalibrated.map { $0.role.shortBadgeName }.joined(separator: listSep)
            parts.append(AuraL10n.controller("controller.pack_apply.part_skipped_uncalibrated", skippedNames))
        }
        if !failedRoles.isEmpty {
            parts.append(AuraL10n.controller("controller.pack_apply.part_failed", failedRoles.joined(separator: listSep)))
        }
        if !parts.isEmpty {
            lifecycleNotice = AuraL10n.controller("controller.format.sentence", parts.joined(separator: sentenceSep))
        }
    }

    func restore(role: CursorRole) {
        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1

        let cgsKey = cgsKey(for: role)
        restoreSingleRoleSafely(key: cgsKey)
        appliedEntryIDsByRole.removeValue(forKey: role)
        baselineEntriesByRole.removeValue(forKey: role)
        activeAppRule = nil
        activeSavedSchemeID = nil
        appliedExpectationsByRole.removeValue(forKey: role)
        sessionState.setAppliedEntries(baselineEntriesByRole)
        if appliedEntryIDsByRole.isEmpty {
            sessionState.activeSessionApplied = false
            sessionState.cleanExit = true
            sessionStore.clearSnapshot()
        }
        sessionStore.save(sessionState)
        diagnosticLogger.log(kind: .cursorRestore, role: role.rawValue, status: "ok")
        errorMessage = nil
    }

    func restore() {
        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1

        let restoredCount = appliedEntryIDsByRole.count
        restoreAllSystemCursorsSafely(clearPersistentSnapshot: true)
        appliedEntryIDsByRole = [:]
        baselineEntriesByRole = [:]
        activeAppRule = nil
        activeSavedSchemeID = nil
        appliedExpectationsByRole = [:]
        sessionState.setAppliedEntries([:])
        sessionState.activeSessionApplied = false
        sessionState.cleanExit = true
        sessionState.lastFailureReason = nil
        sessionStore.save(sessionState)
        diagnosticLogger.log(kind: .cursorRestore, role: "all", status: "ok", count: restoredCount)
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

        let hadAppliedCursor = !appliedEntryIDsByRole.isEmpty || !baselineEntriesByRole.isEmpty || sessionState.activeSessionApplied
        if hadAppliedCursor {
            restoreAllSystemCursorsSafely(clearPersistentSnapshot: true)
        }
        hotkeyRegistrationResult = hotkeyManager?.setEnabled(false) ?? .inactive
        restoreOriginalCursorScaleIfNeeded(saveSession: false)
        appliedEntryIDsByRole = [:]
        baselineEntriesByRole = [:]
        activeAppRule = nil
        activeSavedSchemeID = nil
        appliedExpectationsByRole = [:]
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
        activeBatchSourceKind = .batch
        activeBatchRecordedSources = []
        activeBatchPreferredEntry = nil
        activeBatchAddedEntries = []
        activeBatchDuplicateCopyBatches = []
    }

    func recordActiveBatchSource(_ source: BatchRecordedSource) {
        activeBatchRecordedSources.insert(source)
        if activeBatchRecordedSources == [.zip] {
            activeBatchSourceKind = .zip
            activeBatchSourceBadge = AuraL10n.controller("controller.import.source_badge.zip")
        } else if activeBatchRecordedSources == [.cape] {
            activeBatchSourceKind = .batch
            activeBatchSourceBadge = AuraL10n.controller("controller.import.source_badge.cape")
        } else if activeBatchRecordedSources == [.xcursor] {
            activeBatchSourceKind = .batch
            activeBatchSourceBadge = AuraL10n.controller("controller.import.source_badge.xcursor")
        } else {
            activeBatchSourceKind = .batch
            activeBatchSourceBadge = nil
        }
    }

    private func processImportQueueAsync(
        _ urls: [URL],
        singleInputBatch: Bool,
        promptOnDuplicate: Bool = true
    ) async {
        var index = 0
        while index < urls.count {
            if Task.isCancelled { return }
            let url = urls[index]
            let remaining = Array(urls[(index + 1)...])
            var isDirectory: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)

            if exists && isDirectory.boolValue {
                let hasInf = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]).contains { $0.lastPathComponent.lowercased() == "install.inf" }) ?? false
                if !hasInf && XcursorThemeImporter.looksLikeXcursorThemeFolder(url) {
                    importXcursorThemeFolderIntoBatch(url)
                    index += 1
                    continue
                }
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
                    recordActiveBatchSource(.folder)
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
                    recordActiveBatchSource(.zip)
                    if activeBatchTitle == nil {
                        activeBatchTitle = url.lastPathComponent
                    }
                    if case .noValidCursors(let skippedItems) = error, !skippedItems.isEmpty {
                        for skipped in skippedItems {
                            let target = skipped.role.map {
                                AuraL10n.controller("controller.format.role_file", $0.displayName, skipped.fileName)
                            } ?? skipped.fileName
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
                    recordActiveBatchSource(.zip)
                    if activeBatchTitle == nil {
                        activeBatchTitle = url.lastPathComponent
                    }
                    activeBatchItems.append(ImportReportItem(
                        kind: .failed,
                        displayTarget: url.lastPathComponent,
                        message: errorDescription(error)
                    ))
                    activeBatchSkippedOrFailedCount += 1
                }
            } else if url.pathExtension.lowercased() == "cape" {
                importCapeFileIntoBatch(url)
            } else {
                if singleInputBatch {
                    if let imported = importSingleFile(url, promptOnDuplicate: promptOnDuplicate) {
                        item = imported
                        if duplicateRequest == nil, let entry = library.entry(id: imported.id) {
                            autoApplyAfterImportIfEnabled(entries: [entry])
                        }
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
        recordActiveBatchSource(.zip)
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
                    let applyNote = role.isSystemApplicable
                        ? AuraL10n.controller("controller.import.note.can_apply", role.applyActionTitle)
                        : AuraL10n.controller("controller.import.note.saved_unsupported_full")
                    activeBatchItems.append(ImportReportItem(
                        kind: .imported,
                        displayTarget: AuraL10n.controller("controller.format.role_file", role.displayName, entry.fileName),
                        message: applyNote
                    ))
                } else {
                    let label = outcome.schemeName != nil
                        ? AuraL10n.controller("controller.import.note.loose_with_scheme")
                        : AuraL10n.controller("controller.import.note.loose_generic")
                    activeBatchItems.append(ImportReportItem(
                        kind: .imported,
                        displayTarget: entry.fileName,
                        message: label
                    ))
                }
                activeBatchSuccessCount += 1
                activeBatchAddedEntries.append(entry)
                updatePreferredSelection(with: entry)
            }

            for kept in summary.keptEntries {
                let target = kept.role.map {
                    AuraL10n.controller("controller.format.role_file", $0.displayName, kept.entry.fileName)
                } ?? kept.entry.fileName
                let detail = kept.upgradedToApplicable
                    ? AuraL10n.controller("controller.import.kept_existing_upgraded")
                    : AuraL10n.controller("controller.import.kept_existing")
                activeBatchItems.append(ImportReportItem(
                    kind: .keptExisting,
                    displayTarget: target,
                    message: detail
                ))
                activeBatchKeptCount += 1
                updatePreferredSelection(with: kept.entry)
            }

            for skipped in outcome.skipped {
                let target = skipped.role.map {
                    AuraL10n.controller("controller.format.role_file", $0.displayName, skipped.fileName)
                } ?? skipped.fileName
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
                    let target = skipped.role.map {
                        AuraL10n.controller("controller.format.role_file", $0.displayName, skipped.fileName)
                    } ?? skipped.fileName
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
        recordActiveBatchSource(.folder)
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
                let roleText = entry.role?.displayName ?? AuraL10n.controller("controller.import.fallback_role.cursor")
                let applyNote = entry.role.map {
                    $0.isSystemApplicable
                        ? AuraL10n.controller("controller.import.note.can_apply", $0.applyActionTitle)
                        : AuraL10n.controller("controller.import.note.saved_unsupported_full")
                } ?? AuraL10n.controller("controller.import.note.default_arrow")
                activeBatchItems.append(ImportReportItem(
                    kind: .imported,
                    displayTarget: AuraL10n.controller("controller.format.role_file", roleText, entry.fileName),
                    message: applyNote
                ))
                activeBatchSuccessCount += 1
                activeBatchAddedEntries.append(entry)
                updatePreferredSelection(with: entry)
            }

            for kept in summary.keptEntries {
                let target = kept.role.map {
                    AuraL10n.controller("controller.format.role_file", $0.displayName, kept.entry.fileName)
                } ?? kept.entry.fileName
                let detail = kept.upgradedToApplicable
                    ? AuraL10n.controller("controller.import.kept_existing_upgraded")
                    : AuraL10n.controller("controller.import.kept_existing")
                activeBatchItems.append(ImportReportItem(
                    kind: .keptExisting,
                    displayTarget: target,
                    message: detail
                ))
                activeBatchKeptCount += 1
                updatePreferredSelection(with: kept.entry)
            }

            for skipped in outcome.skipped {
                let target = skipped.role.map {
                    AuraL10n.controller("controller.format.role_file", $0.displayName, skipped.fileName)
                } ?? skipped.fileName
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
                    let target = skipped.role.map {
                        AuraL10n.controller("controller.format.role_file", $0.displayName, skipped.fileName)
                    } ?? skipped.fileName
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
        recordActiveBatchSource(.singleFile)
        do {
            let rawData = try Data(contentsOf: url)
            let converted = try convertSingleXcursorIfApplicable(data: rawData, sourceURL: url)
            let data = converted?.data ?? rawData
            let effectiveURL = converted?.virtualURL ?? url
            let asset = try parseAsset(data)
            let hash = CursorLibrary.hash(data)

            if let existing = library.entry(matching: hash) {
                activeBatchItems.append(ImportReportItem(
                    kind: .keptExisting,
                    displayTarget: url.lastPathComponent,
                    message: AuraL10n.controller("controller.import.kept_existing")
                ))
                activeBatchKeptCount += 1
                updatePreferredSelection(with: existing)
                return
            }

            let entry = try library.add(data: data, sourceURL: effectiveURL, hash: hash)
            let imported = try makeImportedCursor(entry: entry)
            cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
            activeBatchItems.append(ImportReportItem(
                kind: .imported,
                displayTarget: effectiveURL.lastPathComponent,
                message: summary(for: asset)
            ))
            activeBatchSuccessCount += 1
            activeBatchAddedEntries.append(entry)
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

    func updatePreferredSelection(with entry: LibraryEntry) {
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
            nextStep = AuraL10n.controller("controller.import.next_step_failed")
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
        if activeBatchSuccessCount > 0 {
            summaryParts.append(AuraL10n.controller("controller.import.summary.added", activeBatchSuccessCount))
        }
        if activeBatchKeptCount > 0 {
            summaryParts.append(AuraL10n.controller("controller.import.summary.kept", activeBatchKeptCount))
        }
        if activeBatchSkippedOrFailedCount > 0 {
            summaryParts.append(AuraL10n.controller("controller.import.summary.skipped_or_failed", activeBatchSkippedOrFailedCount))
        }
        let summaryLine: String
        if isAllDuplicateZip {
            let dupKey = activeBatchKeptCount == 1
                ? "controller.import.summary.all_duplicate_zip.one"
                : "controller.import.summary.all_duplicate_zip.other"
            summaryLine = AuraL10n.controller(dupKey, activeBatchKeptCount)
        } else {
            summaryLine = summaryParts.isEmpty
                ? AuraL10n.controller("controller.import.summary.none")
                : summaryParts.joined(separator: " · ")
        }

        pendingDuplicateCopyBatches = isAllDuplicateZip ? activeBatchDuplicateCopyBatches : []

        diagnosticLogger.log(
            kind: .importResult,
            sourceKind: activeBatchSourceKind.rawValue,
            status: status == .success ? "ok" : (status == .partialSuccess ? "partial" : "failed"),
            count: activeBatchSuccessCount + activeBatchKeptCount,
            detail: summaryLine,
            metadata: [
                "added": "\(activeBatchSuccessCount)",
                "kept": "\(activeBatchKeptCount)",
                "skippedOrFailed": "\(activeBatchSkippedOrFailedCount)"
            ]
        )

        importReport = ImportReport(
            status: status,
            sourceBadge: activeBatchSourceBadge,
            title: activeBatchTitle ?? AuraL10n.controller("controller.import.batch_default_title"),
            summaryLine: summaryLine,
            items: activeBatchItems,
            warnings: activeBatchWarnings,
            nextStepSuggestion: nextStep,
            canImportDuplicateCopy: isAllDuplicateZip
        )

        let addedForAutoApply = activeBatchAddedEntries
        if let preferred = activeBatchPreferredEntry {
            selectEntry(preferred)
        }
        resetActiveBatchState()
        if !addedForAutoApply.isEmpty {
            autoApplyAfterImportIfEnabled(entries: addedForAutoApply)
        }
    }

    // MARK: - Lifecycle & CGS

    private func setupLifecycleObserver() {
        lifecycleObserver = SystemLifecycleObserver(
            onWake: { [weak self] in
                self?.handleSystemLifecycleEvent(reason: .wake)
            },
            onScreenParametersChanged: { [weak self] in
                self?.runHealthCheck()
                self?.handleSystemLifecycleEvent(reason: .screenParametersChanged)
            },
            onAppDidBecomeActive: { [weak self] in
                guard let self else { return }
                self.loginItemManager.refreshStatus(expectedEnabled: self.sessionState.wantsLaunchAtLogin)
                self.refreshAccessibilityPointerConflict()
                self.currentCursorScale = CursorScaleBounds.clamp(self.engine.currentCursorScale())
            },
            onFrontmostAppChanged: { [weak self] bundleID, appName in
                self?.handleFrontmostAppChanged(bundleID: bundleID, appName: appName)
            },
            onAppearanceChanged: { [weak self] isDark in
                self?.handleSystemAppearanceChanged(isDark: isDark)
            }
        )
    }

    func cgsKey(for role: CursorRole) -> String {
        if let cap = roleCapabilities[role] {
            return cap.key
        }
        return role.cgsKeySpec?.primary ?? "com.apple.coregraphics.Arrow"
    }

    private func handleStartupSessionRecoveryIfNeeded() -> Bool {
        if let previousError = sessionState.lastFailureReason, !previousError.isEmpty {
            lifecycleNotice = previousError
            sessionState.lastFailureReason = nil
            sessionStore.save(sessionState)
        }

        if sessionState.originalSystemCursorScale != nil && !sessionState.cleanExit {
            restoreOriginalCursorScaleIfNeeded(saveSession: true)
        }
        guard sessionState.didExitUncleanlyWhileApplied else {
            return false
        }

        restoreAllSystemCursorsSafely(clearPersistentSnapshot: true)
        restoreOriginalCursorScaleIfNeeded(saveSession: false)
        crashRecoveredEntriesByRole = sessionState.resolvedEntriesByRole
        // 清空持久化已应用条目，避免用户不重新应用而正常退出后在下次启动自动复活崩溃光标
        sessionState.setAppliedEntries([:])
        sessionState.activeSessionApplied = false
        sessionState.cleanExit = true
        sessionStore.save(sessionState)

        diagnosticLogger.log(
            kind: .crashRecovery,
            status: "recovered",
            count: crashRecoveredEntriesByRole.count,
            detail: "restored system cursors after unclean exit"
        )
        crashRecoveryNotice = AuraL10n.controller("controller.crash_recovery.notice")
        return true
    }

    private func restorePreviousSessionOnStartup() {
        var savedMap = sessionState.resolvedEntriesByRole
        if !savedMap.isEmpty,
           let appearanceScheme = boundSchemeForCurrentAppearance() {
            let resolved = appearanceScheme.resolvedMap()
            if !resolved.isEmpty {
                savedMap = resolved
            }
        }
        guard !savedMap.isEmpty else {
            if let latest = library.entries.last {
                selectEntry(latest)
            }
            scheduleStartupFrontmostAppEvaluation()
            return
        }

        if let preferredID = CursorRole.systemApplicableRoles.compactMap({ savedMap[$0] }).first,
           let entry = library.entry(id: preferredID) {
            selectEntry(entry)
        } else if let latest = library.entries.last {
            selectEntry(latest)
        }

        guard sessionState.cleanExit else { return }
        guard healthState.canApply else {
            lifecycleNotice = AuraL10n.controller("controller.lifecycle.startup_restore_unsupported")
            return
        }

        var appliedAny = false
        var skippedCalibration: [String] = []
        var notices: [String] = []
        for role in CursorRole.systemApplicableRoles {
            guard let entryID = savedMap[role],
                  let entry = library.entry(id: entryID),
                  let loaded = try? makeImportedCursor(entry: entry),
                  canApply(role: role) else { continue }
            if loaded.needsCalibration {
                skippedCalibration.append(role.shortBadgeName)
                continue
            }
            switch apply(cursor: loaded, targetRole: role, isAutomatic: true, refreshImmediately: false, manageUIState: false) {
            case .applied(let warning):
                appliedAny = true
                if let warning {
                    notices.append(AuraL10n.controller("controller.format.role_detail", role.shortBadgeName, warning))
                }
            case .failed(let detail):
                notices.append(detail)
            case .stale:
                break
            }
        }
        if appliedAny {
            engine.refreshCursor()
        }
        if !skippedCalibration.isEmpty {
            let joined = skippedCalibration.joined(separator: AuraL10n.controller("controller.separator.list"))
            let skipKey = skippedCalibration.count == 1
                ? "controller.lifecycle.startup_skipped_uncalibrated.one"
                : "controller.lifecycle.startup_skipped_uncalibrated.other"
            notices.append(AuraL10n.controller(skipKey, joined))
        }
        if !notices.isEmpty {
            lifecycleNotice = notices.joined(separator: " ")
        }
        scheduleStartupFrontmostAppEvaluation()
    }

    private func scheduleStartupFrontmostAppEvaluation() {
        // 延后至 AppDelegate.applicationDidFinishLaunching 完成激活判定后再评估当前前台应用：
        // - 交互式启动（AuraCursor 成为前台）：跳过覆盖，保持用户全局基线；
        // - 后台启动 / 登录项静默启动 / macOS 15 协作式焦点抑制：立即命中当前前台应用规则。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.reEvaluateCurrentFrontmostApp()
        }
    }

    @discardableResult
    private func apply(
        cursor: ImportedCursor,
        targetRole: CursorRole,
        isAutomatic: Bool,
        refreshImmediately: Bool = true,
        manageUIState: Bool = true
    ) -> SingleApplyOutcome {
        duplicateRequest = nil
        retryWorkItem?.cancel()
        retryWorkItem = nil

        guard targetRole.isSystemApplicable else {
            let roleName = cursor.role?.displayName ?? AuraL10n.controller("controller.apply.unsupported_role_fallback")
            let msg = AuraL10n.controller("controller.apply.unsupported_role", roleName)
            if manageUIState { errorMessage = msg }
            return .failed(msg)
        }

        guard healthState.canApply else {
            let msg = healthState.noticeText ?? AuraL10n.controller("controller.apply.cgs_unavailable")
            if manageUIState { errorMessage = msg }
            return .failed(msg)
        }

        guard canApply(role: targetRole) else {
            let msg = capabilityNotice(for: targetRole) ?? AuraL10n.controller("controller.apply.role_unsupported", targetRole.displayName)
            if manageUIState { errorMessage = msg }
            return .failed(msg)
        }

        applyGeneration &+= 1
        let currentGeneration = applyGeneration
        let previousAppliedID = appliedEntryIDsByRole[targetRole]
        let key = cgsKey(for: targetRole)

        do {
            let result = try registerCursorToSystem(
                cursor,
                role: targetRole,
                key: key,
                refresh: refreshImmediately,
                allowSnapshotCreation: previousAppliedID == nil
            )
            guard currentGeneration == applyGeneration else { return .stale }

            appliedEntryIDsByRole[targetRole] = cursor.id
            baselineEntriesByRole[targetRole] = cursor.id
            activeAppRule = nil
            activeSavedSchemeID = nil
            appliedExpectationsByRole[targetRole] = result.expectation
            crashRecoveryNotice = nil
            crashRecoveredEntriesByRole = [:]
            sessionState.setAppliedEntries(baselineEntriesByRole)
            sessionState.activeSessionApplied = true
            sessionState.cleanExit = false
            sessionState.lastFailureReason = nil
            sessionStore.save(sessionState)
            diagnosticLogger.log(
                kind: .cursorApply,
                role: targetRole.rawValue,
                status: result.warning == nil ? "ok" : "degraded",
                detail: result.warning
            )
            if manageUIState {
                errorMessage = result.warning
            }
            return .applied(warning: result.warning)
        } catch {
            guard currentGeneration == applyGeneration else { return .stale }
            let message = errorDescription(error)
            diagnosticLogger.log(
                kind: .cursorApply,
                role: targetRole.rawValue,
                status: "failed",
                detail: message
            )
            if isAutomatic {
                restoreSingleRoleSafely(key: key)
                appliedEntryIDsByRole.removeValue(forKey: targetRole)
                appliedExpectationsByRole.removeValue(forKey: targetRole)
                sessionState.setAppliedEntries(appliedEntryIDsByRole)
                if appliedEntryIDsByRole.isEmpty {
                    sessionState.activeSessionApplied = false
                    sessionState.cleanExit = true
                }
                let detail = AuraL10n.controller("controller.apply.auto_restore_failed", targetRole.displayName, message)
                sessionState.lastFailureReason = detail
                sessionStore.save(sessionState)
                if manageUIState {
                    lifecycleNotice = detail
                }
                return .failed(detail)
            }

            if let previousAppliedID,
               let prevEntry = library.entry(id: previousAppliedID),
               let prevCursor = try? makeImportedCursor(entry: prevEntry),
               let restored = try? registerCursorToSystem(
                   prevCursor,
                   role: targetRole,
                   key: key,
                   refresh: true,
                   allowSnapshotCreation: false
               ) {
                appliedEntryIDsByRole[targetRole] = previousAppliedID
                baselineEntriesByRole[targetRole] = previousAppliedID
                appliedExpectationsByRole[targetRole] = restored.expectation
                let detail = AuraL10n.controller("controller.apply.failed_kept_previous", targetRole.displayName, message)
                if manageUIState { errorMessage = detail }
                return .failed(detail)
            } else {
                restoreSingleRoleSafely(key: key)
                appliedEntryIDsByRole.removeValue(forKey: targetRole)
                baselineEntriesByRole.removeValue(forKey: targetRole)
                appliedExpectationsByRole.removeValue(forKey: targetRole)
                sessionState.setAppliedEntries(baselineEntriesByRole)
                if baselineEntriesByRole.isEmpty && appliedEntryIDsByRole.isEmpty {
                    sessionState.activeSessionApplied = false
                    sessionState.cleanExit = true
                    sessionStore.clearSnapshot()
                }
                sessionStore.save(sessionState)
                let detail = AuraL10n.controller("controller.apply.failed_reverted_default", targetRole.displayName, message)
                if manageUIState { errorMessage = detail }
                return .failed(detail)
            }
        }
    }

    func registerCursorToSystem(
        _ cursor: ImportedCursor,
        role: CursorRole,
        key: String,
        refresh: Bool,
        allowSnapshotCreation: Bool
    ) throws -> (expectation: AppliedCursorExpectation, warning: String?) {
        let snapshotDir = sessionStore.snapshotDirectory
        let shouldMirror = preferences.isLeftHandedMode && role.shouldMirrorInLeftHandedMode
        func maybeFlip(_ cg: CGImage, frameCount: Int = 1) -> CGImage {
            let styled = CursorVisualEffect.apply(cursor.visualEffect, to: cg, frameCount: frameCount) ?? cg
            return shouldMirror ? (CursorMirrorTransform.flipHorizontally(styled) ?? styled) : styled
        }
        func effectiveHotspot(for logicalWidth: CGFloat) -> CGPoint {
            shouldMirror
                ? CursorMirrorTransform.mirroredHotspot(cursor.hotspot, logicalWidth: logicalWidth)
                : cursor.hotspot
        }

        switch cursor.asset {
        case .cur(let file):
            let rep = file.multiScaleRepresentations()
            let base = rep.base
            var extras = rep.nativeAdditionalImages
            if extras.isEmpty && max(base.width, base.height) <= 64,
               let scaled2x = engine.scaled(base.image, factor: 2) {
                extras = [scaled2x]
            }
            let logicalSize = CGSize(width: base.width, height: base.height)
            let hotspot = effectiveHotspot(for: logicalSize.width)
            _ = try engine.apply(
                key: key,
                spriteSheet: maybeFlip(base.image),
                size: logicalSize,
                hotspot: hotspot,
                frameCount: 1,
                frameDuration: 0,
                additionalSheets: extras.map { maybeFlip($0) },
                snapshotDirectory: snapshotDir,
                keep: true,
                refresh: refresh,
                allowSnapshotCreation: allowSnapshotCreation
            )
            return (
                AppliedCursorExpectation(
                    role: role,
                    key: key,
                    entryID: cursor.id,
                    size: logicalSize,
                    hotspot: hotspot,
                    frameCount: 1
                ),
                nil
            )

        case .svg(_, _, let rendered):
            let logicalSize = rendered.logicalSize
            let hotspot = effectiveHotspot(for: logicalSize.width)
            let img1x = maybeFlip(rendered.image1x)
            let img2x = maybeFlip(rendered.image2x)
            let img3x = maybeFlip(rendered.image3x)
            do {
                _ = try engine.apply(
                    key: key,
                    spriteSheet: img1x,
                    size: logicalSize,
                    hotspot: hotspot,
                    frameCount: 1,
                    frameDuration: 0,
                    additionalSheets: [img2x, img3x],
                    snapshotDirectory: snapshotDir,
                    keep: true,
                    refresh: refresh,
                    allowSnapshotCreation: allowSnapshotCreation
                )
                return (
                    AppliedCursorExpectation(
                        role: role,
                        key: key,
                        entryID: cursor.id,
                        size: logicalSize,
                        hotspot: hotspot,
                        frameCount: 1
                    ),
                    nil
                )
            } catch {
                // 若当前系统版本不支持 3x 图像数组，自动降级为 1x/2x 注册
                _ = try engine.apply(
                    key: key,
                    spriteSheet: img1x,
                    size: logicalSize,
                    hotspot: hotspot,
                    frameCount: 1,
                    frameDuration: 0,
                    additionalSheets: [img2x],
                    snapshotDirectory: snapshotDir,
                    keep: true,
                    refresh: refresh,
                    allowSnapshotCreation: allowSnapshotCreation
                )
                return (
                    AppliedCursorExpectation(
                        role: role,
                        key: key,
                        entryID: cursor.id,
                        size: logicalSize,
                        hotspot: hotspot,
                        frameCount: 1
                    ),
                    AuraL10n.controller("controller.apply.svg_downgraded_2x")
                )
            }

        case .ani(let file):
            let logicalSize = CGSize(width: file.width, height: file.height)
            let hotspot = effectiveHotspot(for: logicalSize.width)
            do {
                let sheet = try file.makeSpriteSheet(speedMultiplier: cursor.animationSpeed)
                let flippedSheet = maybeFlip(sheet.image, frameCount: sheet.frameCount)
                let extras = [engine.scaled(flippedSheet, factor: 2)].compactMap { $0 }
                let registeredFrames = CGSAnimationClamper.effectiveRegisteredFrameCount(UInt(sheet.frameCount))
                _ = try engine.apply(
                    key: key,
                    spriteSheet: flippedSheet,
                    size: logicalSize,
                    hotspot: hotspot,
                    frameCount: UInt(sheet.frameCount),
                    frameDuration: sheet.frameDuration,
                    additionalSheets: extras,
                    snapshotDirectory: snapshotDir,
                    keep: true,
                    refresh: refresh,
                    allowSnapshotCreation: allowSnapshotCreation
                )
                return (
                    AppliedCursorExpectation(
                        role: role,
                        key: key,
                        entryID: cursor.id,
                        size: logicalSize,
                        hotspot: hotspot,
                        frameCount: registeredFrames
                    ),
                    nil
                )
            } catch {
                let firstFrame = maybeFlip(file.frames[0].image)
                let fallbackSize = CGSize(width: firstFrame.width, height: firstFrame.height)
                let fallbackHotspot = effectiveHotspot(for: fallbackSize.width)
                _ = try engine.apply(
                    key: key,
                    image: firstFrame,
                    hotspot: fallbackHotspot,
                    snapshotDirectory: snapshotDir,
                    keep: true,
                    refresh: refresh,
                    allowSnapshotCreation: allowSnapshotCreation
                )
                return (
                    AppliedCursorExpectation(
                        role: role,
                        key: key,
                        entryID: cursor.id,
                        size: fallbackSize,
                        hotspot: fallbackHotspot,
                        frameCount: 1
                    ),
                    AuraL10n.controller("controller.apply.ani_fallback_first_frame", errorDescription(error))
                )
            }
        }
    }

    private func handleSystemLifecycleEvent(reason: SystemLifecycleEventReason) {
        guard !appliedExpectationsByRole.isEmpty else { return }
        let currentGeneration = applyGeneration

        var driftedRoles: [CursorRole] = []
        for (role, expectation) in appliedExpectationsByRole {
            if !engine.matchesCurrentCursor(
                key: expectation.key,
                expectedSize: expectation.size,
                expectedHotspot: expectation.hotspot,
                expectedFrameCount: expectation.frameCount
            ) {
                driftedRoles.append(role)
            }
        }
        guard !driftedRoles.isEmpty else { return }
        diagnosticLogger.log(
            kind: .lifecycleEvent,
            status: "drift_detected",
            count: driftedRoles.count,
            detail: reason.logKey,
            metadata: ["roles": driftedRoles.map(\.rawValue).joined(separator: ",")]
        )

        attemptReapplyAfterSystemEvent(
            roles: driftedRoles,
            reason: reason,
            generation: currentGeneration,
            allowRetry: true
        )
    }

    private func attemptReapplyAfterSystemEvent(
        roles: [CursorRole],
        reason: SystemLifecycleEventReason,
        generation: UInt64,
        allowRetry: Bool
    ) {
        guard generation == applyGeneration else { return }

        var failedRoles: [CursorRole] = []
        var lastErrorDetail = ""
        var appliedAny = false

        for role in roles {
            guard let entryID = appliedEntryIDsByRole[role],
                  let entry = library.entry(id: entryID),
                  let cursor = try? makeImportedCursor(entry: entry) else {
                failedRoles.append(role)
                lastErrorDetail = AuraL10n.controller("controller.lifecycle.reapply_missing_file")
                continue
            }
            let key = cgsKey(for: role)
            do {
                let result = try registerCursorToSystem(
                    cursor,
                    role: role,
                    key: key,
                    refresh: false,
                    allowSnapshotCreation: false
                )
                guard generation == applyGeneration else { return }
                appliedExpectationsByRole[role] = result.expectation
                appliedAny = true
            } catch {
                failedRoles.append(role)
                lastErrorDetail = errorDescription(error)
            }
        }

        if appliedAny {
            engine.refreshCursor()
            if failedRoles.isEmpty {
                diagnosticLogger.log(
                    kind: .lifecycleEvent,
                    status: "reapplied",
                    count: roles.count,
                    detail: reason.logKey
                )
            }
        }

        guard !failedRoles.isEmpty, generation == applyGeneration else { return }
        if allowRetry {
            retryWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self] in
                self?.attemptReapplyAfterSystemEvent(
                    roles: failedRoles,
                    reason: reason,
                    generation: generation,
                    allowRetry: false
                )
            }
            retryWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: workItem)
        } else {
            fallbackAfterSystemEventFailure(roles: failedRoles, reason: reason, detail: lastErrorDetail)
        }
    }

    private func fallbackAfterSystemEventFailure(roles: [CursorRole], reason: SystemLifecycleEventReason, detail: String) {
        for role in roles {
            restoreSingleRoleSafely(key: cgsKey(for: role))
            appliedEntryIDsByRole.removeValue(forKey: role)
            appliedExpectationsByRole.removeValue(forKey: role)
        }
        sessionState.setAppliedEntries(appliedEntryIDsByRole)
        if appliedEntryIDsByRole.isEmpty {
            sessionState.activeSessionApplied = false
            sessionState.cleanExit = true
            sessionStore.clearSnapshot()
        }
        let names = roles.map(\.shortBadgeName).joined(separator: AuraL10n.controller("controller.separator.list"))
        sessionState.lastFailureReason = AuraL10n.controller(
            "controller.lifecycle.reapply_failed_fallback",
            reason.localizedLabel,
            names,
            detail
        )
        sessionStore.save(sessionState)
        diagnosticLogger.log(
            kind: .lifecycleEvent,
            status: "fallback",
            count: roles.count,
            detail: sessionState.lastFailureReason
        )
        lifecycleNotice = sessionState.lastFailureReason
    }

    func restoreSingleRoleSafely(key: String) {
        let snapshotDir = sessionStore.snapshotDirectory
        let hasOtherApplied = appliedEntryIDsByRole.keys.contains { cgsKey(for: $0) != key }
        let hasOtherSnapshotted = engine.snapshotKeys(at: snapshotDir).contains { $0 != key }
        let shouldDisableDock = !hasOtherApplied && !hasOtherSnapshotted
        if engine.hasValidSnapshot(at: snapshotDir, key: key) {
            do {
                try engine.restore(keys: [key], from: snapshotDir, pruneRestoredKeys: true)
            } catch {
                engine.fallbackToSystemArrow(key: key, disableDockOverride: shouldDisableDock)
                engine.pruneSnapshotEntry(key: key, from: snapshotDir)
            }
        } else {
            engine.fallbackToSystemArrow(key: key, disableDockOverride: shouldDisableDock)
            engine.pruneSnapshotEntry(key: key, from: snapshotDir)
        }
    }

    func restoreAllSystemCursorsSafely(clearPersistentSnapshot: Bool) {
        let snapshotDir = sessionStore.snapshotDirectory
        let snapKeys = engine.snapshotKeys(at: snapshotDir)
        if !snapKeys.isEmpty {
            do {
                try engine.restoreAll(from: snapshotDir)
            } catch {
                for (idx, key) in snapKeys.enumerated() {
                    engine.fallbackToSystemArrow(key: key, disableDockOverride: idx == snapKeys.count - 1)
                }
            }
        } else {
            let fallbackKeys = Array(Set(appliedEntryIDsByRole.keys.map { cgsKey(for: $0) }))
            if fallbackKeys.isEmpty {
                engine.fallbackToSystemArrow(key: "com.apple.coregraphics.Arrow", disableDockOverride: true)
            } else {
                for (idx, key) in fallbackKeys.enumerated() {
                    engine.fallbackToSystemArrow(key: key, disableDockOverride: idx == fallbackKeys.count - 1)
                }
            }
        }
        if clearPersistentSnapshot {
            sessionStore.clearSnapshot()
        }
    }

    func evaluateDisplayConfiguration() -> (summary: String, notice: String?) {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            return (
                AuraL10n.controller("controller.health.display.none_summary"),
                AuraL10n.controller("controller.health.display.none_notice")
            )
        }

        let scales = screens.map { Int(($0.backingScaleFactor * 10).rounded()) }
        let scaleLabels = screens.map { screen -> String in
            let factor = screen.backingScaleFactor
            if factor == floor(factor) {
                return "\(Int(factor))x"
            }
            return String(format: "%.1fx", factor)
        }
        let summaryKey = screens.count == 1
            ? "controller.health.display.summary.one"
            : "controller.health.display.summary.other"
        let summary = AuraL10n.controller(summaryKey, screens.count, scaleLabels.joined(separator: " + "))

        let hasMirroredDisplay = screens.contains { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
                return false
            }
            return CGDisplayIsInMirrorSet(id) != 0
        }
        let hasUnusualScale = scales.contains { $0 != 10 && $0 != 20 }

        if hasMirroredDisplay {
            return (summary, AuraL10n.controller("controller.health.display.mirrored_notice"))
        }
        if hasUnusualScale {
            return (
                summary,
                AuraL10n.controller("controller.health.display.unusual_scale_notice", scaleLabels.joined(separator: " / "))
            )
        }
        return (summary, nil)
    }

    private func importSingleFile(_ url: URL, promptOnDuplicate: Bool) -> ImportedCursor? {
        let sourceKind = DiagnosticSanitizer.sourceKind(for: url)
        do {
            let rawData = try Data(contentsOf: url)
            let converted = try convertSingleXcursorIfApplicable(data: rawData, sourceURL: url)
            let data = converted?.data ?? rawData
            let effectiveURL = converted?.virtualURL ?? url
            let asset = try parseAsset(data)
            let hash = CursorLibrary.hash(data)

            if let existing = library.entry(matching: hash) {
                if promptOnDuplicate {
                    duplicateRequest = DuplicateRequest(
                        data: data,
                        sourceURL: effectiveURL,
                        hash: hash,
                        existing: existing
                    )
                    results.append(ImportResult(
                        fileName: effectiveURL.lastPathComponent,
                        message: AuraL10n.controller("controller.import.duplicate_prompt"),
                        isError: false,
                        isDuplicatePrompt: true
                    ))
                } else {
                    results.append(ImportResult(
                        fileName: effectiveURL.lastPathComponent,
                        message: AuraL10n.controller("controller.import.kept_existing"),
                        isError: false
                    ))
                }
                diagnosticLogger.log(kind: .importResult, sourceKind: sourceKind, status: "kept", count: 1)
                return try makeImportedCursor(entry: existing)
            }

            let entry = try library.add(data: data, sourceURL: effectiveURL, hash: hash)
            let imported = try makeImportedCursor(entry: entry)
            cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
            let notePrefix = converted.map { "\($0.note) · " } ?? ""
            results.append(ImportResult(
                fileName: effectiveURL.lastPathComponent,
                message: notePrefix + summary(for: asset),
                isError: false
            ))
            diagnosticLogger.log(
                kind: .importResult,
                sourceKind: sourceKind,
                status: "ok",
                count: 1,
                detail: summary(for: asset)
            )
            return imported
        } catch {
            let reason = errorDescription(error)
            results.append(ImportResult(
                fileName: url.lastPathComponent,
                message: reason,
                isError: true
            ))
            diagnosticLogger.log(
                kind: .importResult,
                sourceKind: sourceKind,
                status: "failed",
                count: 0,
                detail: reason
            )
            return nil
        }
    }

    func makeImportedCursor(entry: LibraryEntry) throws -> ImportedCursor {
        let url = library.fileURL(for: entry)
        let data = try Data(contentsOf: url)
        let asset = try parseAsset(data, logicalSize: entry.logicalSize)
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
            packID: entry.packID,
            packName: entry.packName,
            schemeName: entry.schemeName,
            role: entry.role,
            animationSpeed: AniFile.clampedSpeed(entry.animationSpeed ?? 1.0),
            visualEffect: entry.visualEffect ?? .none
        )
    }

    private func parseAsset(_ data: Data, logicalSize: Int? = nil) throws -> CursorAsset {
        if SvgParser.looksLikeSVG(data) {
            let svg = try SvgParser.parse(data)
            let resolvedSize = SvgFile.clampedLogicalSize(logicalSize ?? svg.defaultLogicalSize)
            let rendered = try svg.renderMultiScale(logicalSize: resolvedSize)
            return .svg(svg, logicalSize: resolvedSize, rendered: rendered)
        }
        if AniParser.looksLikeANI(data) {
            return .ani(try AniParser.parse(data))
        }
        return .cur(try CurParser.parse(data))
    }

    private func summary(for asset: CursorAsset) -> String {
        switch asset {
        case .cur(let file):
            let rep = file.multiScaleRepresentations()
            let key = file.images.count == 1
                ? "controller.import.asset_summary.cur.one"
                : "controller.import.asset_summary.cur.other"
            return AuraL10n.controller(key, String(rep.base.width), String(rep.base.height), file.images.count)
        case .ani(let file):
            let duration = String(format: "%.2f", file.totalDuration)
            let key = file.frameCount == 1
                ? "controller.import.asset_summary.ani.one"
                : "controller.import.asset_summary.ani.other"
            return AuraL10n.controller(key, String(file.width), String(file.height), file.frameCount, duration)
        case .svg(_, _, let rendered):
            return AuraL10n.controller(
                "controller.import.asset_summary.svg",
                String(Int(rendered.logicalSize.width)),
                String(Int(rendered.logicalSize.height))
            )
        }
    }

    private func refreshSummaries() {
        for entry in library.entries where summaries[entry.id] == nil {
            if let imported = try? makeImportedCursor(entry: entry) {
                cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
            }
        }
    }

    func cacheSummary(for entry: LibraryEntry, asset: CursorAsset, needsCalibration: Bool) {
        summaries[entry.id] = makeSummary(
            asset: asset,
            needsCalibration: needsCalibration,
            visualEffect: entry.visualEffect ?? .none
        )
    }

    private func makeSummary(
        asset: CursorAsset,
        needsCalibration: Bool,
        visualEffect: CursorVisualEffect = .none
    ) -> LibraryEntrySummary {
        let thumbnail = asset.makeMultiRepNSImage(visualEffect: visualEffect)
        return LibraryEntrySummary(
            thumbnail: thumbnail,
            isAnimated: asset.isAnimated,
            isVector: asset.isVector,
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
              last.isDuplicatePrompt else { return }
        removeLast()
    }
}
