import SwiftUI

struct ImportReportView: View {
    let report: ImportReport
    var onImportDuplicateCopy: (() -> Void)? = nil
    let onDismiss: () -> Void

    @Environment(\.locale) private var locale
    @State private var isExpanded = true

    var body: some View {
        let _ = locale
        VStack(alignment: .leading, spacing: AuraSpacing.sm) {
            HStack(spacing: AuraSpacing.sm + 2) {
                Image(systemName: statusIcon)
                    .foregroundStyle(statusColor)
                    .font(.callout)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: AuraSpacing.xs + 2) {
                        AuraBadge(
                            text: statusBadgeText,
                            tint: statusColor,
                            fontWeight: .semibold
                        )

                        if let sourceBadge = report.sourceBadge {
                            AuraBadge(
                                text: sourceBadge,
                                tint: AuraPalette.primaryAccent
                            )
                        }

                        Text(report.title)
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Text(report.summaryLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if report.canImportDuplicateCopy, let onImportDuplicateCopy {
                    Button(AuraL10n.sheets("sheets.import_report.import_duplicate_copy")) {
                        onImportDuplicateCopy()
                    }
                    .font(.caption)
                    .auraGlassButtonStyle(prominent: false)
                }

                if !report.items.isEmpty || !report.warnings.isEmpty {
                    Button(isExpanded
                           ? AuraL10n.sheets("sheets.import_report.collapse_details")
                           : AuraL10n.sheets("sheets.import_report.expand_details")) {
                        isExpanded.toggle()
                    }
                    .font(.caption)
                    .buttonStyle(.plain)
                    .foregroundStyle(AuraPalette.primaryAccent)
                }

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AuraL10n.sheets("sheets.import_report.a11y.dismiss"))
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(headerAccessibilityLabel)

            if isExpanded {
                if !report.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(report.warnings.enumerated()), id: \.offset) { _, warning in
                            Label(warning, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(AuraPalette.warning)
                                .focusable()
                                .accessibilityLabel(AuraL10n.sheets("sheets.import_report.a11y.warning", warning))
                        }
                    }
                }

                if !report.items.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: AuraSpacing.xs) {
                            ForEach(report.items) { item in
                                HStack(alignment: .top, spacing: AuraSpacing.xs + 2) {
                                    Image(systemName: item.kind.iconName)
                                        .font(.caption2)
                                        .foregroundStyle(item.kind.color)
                                        .padding(.top, 2)
                                        .accessibilityHidden(true)

                                    Text("[\(item.kind.label)]")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(item.kind.color)

                                    Text(AuraL10n.sheets("sheets.import_report.item_line", item.displayTarget, item.message))
                                        .font(.caption)
                                        .foregroundStyle(item.kind == .failed ? AuraPalette.danger : Color.primary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .focusable()
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel(AuraL10n.sheets("sheets.import_report.a11y.item", item.kind.label, item.displayTarget, item.message))
                            }
                        }
                    }
                    .frame(maxHeight: 130)
                }

                if let nextStep = report.nextStepSuggestion {
                    let suggestionText = AuraL10n.sheets("sheets.import_report.suggestion", nextStep)
                    Label(suggestionText, systemImage: "lightbulb.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .focusable()
                        .accessibilityLabel(suggestionText)
                }
            }
        }
        .padding(AuraSpacing.md)
        .auraGlassCard(cornerRadius: AuraRadius.sm + 2, style: cardStyle)
    }

    private var headerAccessibilityLabel: String {
        if let sourceBadge = report.sourceBadge {
            return AuraL10n.sheets(
                "sheets.import_report.a11y.header_with_source",
                statusBadgeText,
                sourceBadge,
                report.title,
                report.summaryLine
            )
        }
        return AuraL10n.sheets(
            "sheets.import_report.a11y.header",
            statusBadgeText,
            report.title,
            report.summaryLine
        )
    }

    private var statusBadgeText: String {
        switch report.status {
        case .success: return AuraL10n.sheets("sheets.import_report.status.success")
        case .partialSuccess: return AuraL10n.sheets("sheets.import_report.status.partial")
        case .failed: return AuraL10n.sheets("sheets.import_report.status.failed")
        }
    }

    private var statusIcon: String {
        switch report.status {
        case .success: return "checkmark.circle.fill"
        case .partialSuccess: return "exclamationmark.circle.fill"
        case .failed: return "xmark.octagon.fill"
        }
    }

    private var statusColor: Color {
        switch report.status {
        case .success: return AuraPalette.success
        case .partialSuccess: return AuraPalette.warning
        case .failed: return AuraPalette.danger
        }
    }

    private var cardStyle: GlassSurfaceStyle {
        switch report.status {
        case .success: return .subtle
        case .partialSuccess: return .tinted(AuraPalette.warning)
        case .failed: return .tinted(AuraPalette.danger)
        }
    }
}
