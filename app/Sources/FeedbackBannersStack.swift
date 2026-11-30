import SwiftUI

struct FeedbackBannersStack: View {
    @ObservedObject var controller: CursorController
    @ObservedObject var loginItemManager: LoginItemManager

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
                    Text("正在解压与解析指针包，并校验路径安全…")
                        .font(.callout)
                    Spacer()
                    if controller.canCancelImport {
                        Button("取消") {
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
                        Button("重新应用上次光标") {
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
                        Button("打开辅助功能设置") {
                            controller.openAccessibilityDisplaySettings()
                        }
                        .auraGlassButtonStyle(prominent: false)
                        Button("重新检测") {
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
                        Button("重新检测") {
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
                        Button("打开系统设置") {
                            loginItemManager.openSystemSettings()
                        }
                        .auraGlassButtonStyle(prominent: false)
                    } else {
                        Button("重新开启") {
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
                HStack(spacing: AuraSpacing.md) {
                    Image(systemName: "doc.on.doc.fill")
                        .foregroundStyle(AuraPalette.primaryAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("已存在相同内容")
                            .font(.callout.weight(.semibold))
                        Text("“\(request.sourceURL.lastPathComponent)”与库中的“\(request.existing.fileName)”内容相同。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("保留现有（含已校准热点）") {
                        controller.keepExistingDuplicate()
                    }
                    .auraGlassButtonStyle(prominent: false)
                    Button("导入副本") {
                        controller.importDuplicateCopy()
                    }
                    .auraGlassButtonStyle(prominent: true)
                }
                .padding(AuraSpacing.md)
                .auraGlassCard(cornerRadius: AuraRadius.sm + 2, style: .regular)
            }

            if !controller.results.isEmpty && controller.duplicateRequest == nil {
                HStack(alignment: .center, spacing: AuraSpacing.sm + 2) {
                    let hasErrors = controller.results.contains(where: \.isError)
                    if !hasErrors && controller.results.count > 1 {
                        Label(
                            "已处理 \(controller.results.count) 个文件：" + controller.results.map(\.fileName).joined(separator: "、"),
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
                                    "\(result.fileName)：\(result.message)",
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
}
