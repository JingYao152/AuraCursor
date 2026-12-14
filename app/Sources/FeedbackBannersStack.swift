import SwiftUI

struct FeedbackBannersStack: View {
    @ObservedObject var controller: CursorController
    @ObservedObject var loginItemManager: LoginItemManager
    @Environment(\.locale) private var locale

    private var hasAnyBanner: Bool {
        controller.isImporting
            || controller.importReport != nil
            || controller.crashRecoveryNotice != nil
            || controller.accessibilityPointerConflict != nil
            || controller.healthState.noticeText != nil
            || loginItemManager.externalNotice != nil
            || controller.lifecycleNotice != nil
            || controller.duplicateRequest != nil
            || (!controller.results.isEmpty && controller.duplicateRequest == nil)
            || controller.errorMessage != nil
    }

    var body: some View {
        let _ = locale
        if hasAnyBanner {
            ViewThatFits(in: .vertical) {
                bannersContent
                ScrollView(.vertical, showsIndicators: true) {
                    bannersContent
                }
                .frame(maxHeight: 168)
            }
        }
    }

    private var bannersContent: some View {
        VStack(spacing: AuraSpacing.sm) {
            if controller.isImporting {
                HStack(spacing: AuraSpacing.sm + 2) {
                    ProgressView()
                        .controlSize(.small)
                    Text(AuraL10n.shell("shell.banner.importing"))
                        .font(.callout)
                    Spacer()
                    if controller.canCancelImport {
                        Button(AuraL10n.shell("shell.common.cancel")) {
                            controller.cancelActiveImport()
                        }
                        .auraGlassButtonStyle(prominent: false)
                    }
                }
                .padding(AuraSpacing.sm + 2)
                .auraGlassCard(cornerRadius: AuraRadius.sm + 2, style: .subtle)
            }

            if let report = controller.importReport {
                ImportReportView(
                    report: report,
                    onImportDuplicateCopy: report.canImportDuplicateCopy ? {
                        controller.importDuplicatePackCopies()
                    } : nil,
                    onDismiss: {
                        controller.dismissImportReport()
                    }
                )
            }

            if let crashNotice = controller.crashRecoveryNotice {
                AuraBannerCard(
                    icon: "exclamationmark.shield.fill",
                    tint: AuraPalette.warning,
                    text: crashNotice,
                    style: .tinted(AuraPalette.warning),
                    onDismiss: { controller.dismissCrashRecoveryNotice() }
                ) {
                    if controller.canReapplyAfterCrash {
                        Button(AuraL10n.shell("shell.banner.reapply_last")) {
                            controller.reapplyLastEntryAfterCrash()
                        }
                        .auraGlassButtonStyle(prominent: false)
                    }
                }
            }

            if let conflict = controller.accessibilityPointerConflict {
                AuraBannerCard(
                    icon: "paintbrush.pointed.fill",
                    tint: AuraPalette.warning,
                    text: conflict.summaryMessage,
                    style: .tinted(AuraPalette.warning),
                    actions: {
                        Button(AuraL10n.shell("shell.banner.open_accessibility")) {
                            controller.openAccessibilityDisplaySettings()
                        }
                        .auraGlassButtonStyle(prominent: false)
                        Button(AuraL10n.shell("shell.banner.recheck")) {
                            controller.refreshAccessibilityPointerConflict()
                        }
                        .auraGlassButtonStyle(prominent: false)
                    }
                )
            }

            if let healthNotice = controller.healthState.noticeText {
                let isUnavailable = !controller.healthState.canApply
                AuraBannerCard(
                    icon: isUnavailable ? "xmark.shield.fill" : "exclamationmark.triangle.fill",
                    tint: isUnavailable ? AuraPalette.danger : AuraPalette.warning,
                    text: healthNotice,
                    style: .tinted(isUnavailable ? AuraPalette.danger : AuraPalette.warning),
                    actions: {
                        Button(AuraL10n.shell("shell.banner.recheck")) {
                            controller.runHealthCheck()
                        }
                        .auraGlassButtonStyle(prominent: false)
                    }
                )
            }

            if let loginNotice = loginItemManager.externalNotice {
                AuraBannerCard(
                    icon: "power.circle.fill",
                    tint: AuraPalette.warning,
                    text: loginNotice,
                    style: .subtle,
                    onDismiss: { loginItemManager.dismissNotice() }
                ) {
                    if case .requiresApproval = loginItemManager.status {
                        Button(AuraL10n.shell("shell.banner.open_system_settings")) {
                            loginItemManager.openSystemSettings()
                        }
                        .auraGlassButtonStyle(prominent: false)
                    } else {
                        Button(AuraL10n.shell("shell.banner.reenable")) {
                            controller.setLaunchAtLogin(true)
                        }
                        .auraGlassButtonStyle(prominent: false)
                    }
                }
            }

            if let lifecycleNotice = controller.lifecycleNotice {
                AuraBannerCard(
                    icon: "info.circle.fill",
                    tint: AuraPalette.primaryAccent,
                    text: lifecycleNotice,
                    style: .subtle,
                    onDismiss: { controller.dismissLifecycleNotice() }
                )
            }

            if let request = controller.duplicateRequest {
                let sourceName = request.sourceURL.lastPathComponent
                let existingName = request.existing.fileName
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AuraSpacing.md) {
                        duplicateBannerInfo(sourceName: sourceName, existingName: existingName)
                        Spacer(minLength: AuraSpacing.sm)
                        duplicateBannerActions
                    }
                    VStack(alignment: .leading, spacing: AuraSpacing.sm) {
                        duplicateBannerInfo(sourceName: sourceName, existingName: existingName)
                        HStack(spacing: AuraSpacing.sm) {
                            Spacer(minLength: 0)
                            duplicateBannerActions
                        }
                    }
                }
                .padding(AuraSpacing.md)
                .auraGlassCard(cornerRadius: AuraRadius.sm + 2, style: .regular)
            }

            if !controller.results.isEmpty && controller.duplicateRequest == nil {
                HStack(alignment: .center, spacing: AuraSpacing.sm + 2) {
                    let hasErrors = controller.results.contains(where: \.isError)
                    if !hasErrors && controller.results.count > 1 {
                        let separator = AuraL10n.shell("shell.common.list_separator")
                        let joinedNames = controller.results.map(\.fileName).joined(separator: separator)
                        Label(
                            AuraL10n.shell(
                                "shell.banner.results.processed_files",
                                controller.results.count,
                                joinedNames
                            ),
                            systemImage: "checkmark.circle.fill"
                        )
                        .foregroundStyle(.secondary)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(controller.results) { result in
                                Label(
                                    AuraL10n.shell("shell.banner.results.item", result.fileName, result.message),
                                    systemImage: result.isError ? "xmark.octagon.fill" : "checkmark.circle.fill"
                                )
                                .foregroundStyle(result.isError ? AuraPalette.danger : .secondary)
                                .font(.caption)
                            }
                        }
                    }
                    Spacer()
                    Button {
                        controller.dismissResults()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(AuraL10n.shell("shell.banner.dismiss"))
                    .accessibilityLabel(AuraL10n.shell("shell.banner.dismiss"))
                }
                .padding(.horizontal, AuraSpacing.md)
                .padding(.vertical, AuraSpacing.sm)
                .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
            }

            if let error = controller.errorMessage {
                AuraBannerCard(
                    icon: "exclamationmark.triangle.fill",
                    tint: AuraPalette.danger,
                    text: error,
                    style: .tinted(AuraPalette.danger),
                    onDismiss: { controller.dismissError() }
                )
            }
        }
    }

    @ViewBuilder
    private func duplicateBannerInfo(sourceName: String, existingName: String) -> some View {
        HStack(spacing: AuraSpacing.md) {
            Image(systemName: "doc.on.doc.fill")
                .foregroundStyle(AuraPalette.primaryAccent)
            VStack(alignment: .leading, spacing: 2) {
                Text(AuraL10n.shell("shell.banner.duplicate.title"))
                    .font(.callout.weight(.semibold))
                Text(AuraL10n.shell("shell.banner.duplicate.message", sourceName, existingName))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var duplicateBannerActions: some View {
        Button(AuraL10n.shell("shell.banner.duplicate.keep_existing")) {
            controller.keepExistingDuplicate()
        }
        .fixedSize(horizontal: true, vertical: false)
        .auraGlassButtonStyle(prominent: false)
        .help(AuraL10n.shell("shell.banner.duplicate.keep_existing.help"))

        Button(AuraL10n.shell("shell.banner.duplicate.import_copy")) {
            controller.importDuplicateCopy()
        }
        .fixedSize(horizontal: true, vertical: false)
        .auraGlassButtonStyle(prominent: true)
    }
}
