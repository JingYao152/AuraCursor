import AppKit
import Foundation
import UniformTypeIdentifiers

extension CursorController {
    func acknowledgeFirstLaunchDisclosure() {
        isShowingFirstLaunchDisclosure = false
        isFirstLaunchDisclosureMandatory = false
        if sessionState.hasAcknowledgedFirstLaunchDisclosure != true {
            sessionState.hasAcknowledgedFirstLaunchDisclosure = true
            sessionStore.save(sessionState)
        }
    }

    func openFirstLaunchDisclosure() {
        isFirstLaunchDisclosureMandatory = false
        isShowingFirstLaunchDisclosure = true
    }

    func buildDiagnosticBundle() -> DiagnosticBundle {
        let info = Bundle.main.infoDictionary
        let appVersion = (info?["CFBundleShortVersionString"] as? String) ?? "0.1"
        let buildNumber = (info?["CFBundleVersion"] as? String) ?? "1"

        #if arch(arm64)
        let arch = "arm64"
        #elseif arch(x86_64)
        let arch = "x86_64"
        #else
        let arch = "unknown"
        #endif

        let displayEval = evaluateDisplayConfiguration()
        let system = DiagnosticBundle.SystemSummary(
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: arch,
            displaySummary: displayEval.summary
        )

        let capabilities = CursorRole.systemApplicableRoles.compactMap { role -> DiagnosticBundle.RoleCapabilitySnapshot? in
            guard let cap = roleCapabilities[role] else { return nil }
            return DiagnosticBundle.RoleCapabilitySnapshot(
                role: role.rawValue,
                key: cap.key,
                isReadable: cap.isReadable,
                error: cap.errorMessage
            )
        }

        let engineSummary = DiagnosticBundle.EngineSummary(
            healthStatus: healthState.shortLabel,
            healthNotice: healthState.noticeText,
            roleCapabilities: capabilities
        )

        let sessionSummary = DiagnosticBundle.SessionSummary(
            appliedRoles: appliedRolesOrdered.map(\.rawValue),
            wantsLaunchAtLogin: sessionState.wantsLaunchAtLogin,
            loginItemStatus: loginItemManager.status.shortLabel,
            libraryEntryCount: library.entries.count
        )

        return DiagnosticBundle(
            appVersion: appVersion,
            buildNumber: buildNumber,
            system: system,
            engine: engineSummary,
            session: sessionSummary,
            recentEvents: diagnosticLogger.recentEvents(limit: 500)
        )
    }

    func exportDiagnosticBundle(to url: URL) throws {
        let bundle = buildDiagnosticBundle()
        let data = try diagnosticLogger.encodeBundle(bundle)
        try data.write(to: url, options: .atomic)
        diagnosticLogger.log(
            kind: .diagnosticExport,
            status: "ok",
            count: bundle.recentEvents.count,
            detail: "exported diagnostic bundle"
        )
    }

    func presentDiagnosticExportPanel() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let fileName = "AuraCursor-Diagnostic-\(formatter.string(from: Date())).json"

        let panel = NSSavePanel()
        panel.title = "导出 AuraCursor 诊断包"
        panel.message = "诊断包仅包含系统/引擎状态与已脱敏的本地事件日志，不含完整文件路径或光标文件内容。"
        panel.nameFieldStringValue = fileName
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        do {
            try exportDiagnosticBundle(to: destination)
            NSWorkspace.shared.activateFileViewerSelecting([destination])
            errorMessage = nil
            lifecycleNotice = "已导出脱敏诊断包：\(destination.lastPathComponent)"
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            diagnosticLogger.log(kind: .diagnosticExport, status: "failed", detail: reason)
            errorMessage = "导出诊断包失败：\(reason)"
        }
    }
}
