import SwiftUI

struct ImportReportView: View {
    let report: ImportReport
    var onImportDuplicateCopy: (() -> Void)? = nil
    let onDismiss: () -> Void

    @State private var isExpanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: statusIcon)
                    .foregroundStyle(statusColor)
                    .font(.callout)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(statusBadgeText)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(statusColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(statusColor.opacity(0.14), in: Capsule())

                        if let sourceBadge = report.sourceBadge {
                            Text(sourceBadge)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.14), in: Capsule())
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
                    Button("导入副本") {
                        onImportDuplicateCopy()
                    }
                    .font(.caption)
                    .auraGlassButtonStyle(prominent: false)
                }

                if !report.items.isEmpty || !report.warnings.isEmpty {
                    Button(isExpanded ? "收起明细" : "展开明细") {
                        isExpanded.toggle()
                    }
                    .font(.caption)
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭导入结果汇总")
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(statusBadgeText)，\(report.sourceBadge.map { "\($0)，" } ?? "")\(report.title)，\(report.summaryLine)")

            if isExpanded {
                if !report.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(report.warnings.enumerated()), id: \.offset) { _, warning in
                            Label(warning, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .focusable()
                                .accessibilityLabel("警告：\(warning)")
                        }
                    }
                }

                if !report.items.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(report.items) { item in
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: item.kind.iconName)
                                        .font(.caption2)
                                        .foregroundStyle(item.kind.color)
                                        .padding(.top, 2)
                                        .accessibilityHidden(true)

                                    Text("[\(item.kind.label)]")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(item.kind.color)

                                    Text("\(item.displayTarget)：\(item.message)")
                                        .font(.caption)
                                        .foregroundStyle(item.kind == .failed ? Color.red : Color.primary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .focusable()
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel("\(item.kind.label)，\(item.displayTarget)，\(item.message)")
                            }
                        }
                    }
                    .frame(maxHeight: 130)
                }

                if let nextStep = report.nextStepSuggestion {
                    Label("建议：\(nextStep)", systemImage: "lightbulb.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .focusable()
                        .accessibilityLabel("建议：\(nextStep)")
                }
            }
        }
        .padding(12)
        .auraGlassCard(cornerRadius: 12, style: cardStyle)
    }

    private var statusBadgeText: String {
        switch report.status {
        case .success: return "导入成功"
        case .partialSuccess: return "部分成功"
        case .failed: return "导入失败"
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
        case .success: return .green
        case .partialSuccess: return .orange
        case .failed: return .red
        }
    }

    private var cardStyle: GlassSurfaceStyle {
        switch report.status {
        case .success: return .subtle
        case .partialSuccess: return .tinted(.orange)
        case .failed: return .tinted(.red)
        }
    }
}
