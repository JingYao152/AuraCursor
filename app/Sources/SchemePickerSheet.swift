import SwiftUI

struct SchemePickerSheet: View {
    let selection: PendingSchemeSelection
    let onConfirm: (InfScheme) -> Void
    let onCancel: () -> Void

    @State private var chosenSchemeID: String

    init(
        selection: PendingSchemeSelection,
        onConfirm: @escaping (InfScheme) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.selection = selection
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        _chosenSchemeID = State(initialValue: selection.schemes.first?.id ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.lg) {
            AuraSheetHeader(
                title: "选择要导入的指针方案",
                subtitle: "“\(selection.folderName)” 中的 \(selection.inspection.infFileName) 包含 \(selection.schemes.count) 个方案，请选择一个导入（不会合并多个方案）。",
                icon: "folder.badge.questionmark",
                iconTint: AuraPalette.primaryAccent,
                titleFont: .headline
            )

            List(selection.schemes, selection: $chosenSchemeID) { scheme in
                HStack(spacing: AuraSpacing.sm + 2) {
                    Image(systemName: chosenSchemeID == scheme.id ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(chosenSchemeID == scheme.id ? AuraPalette.primaryAccent : AuraPalette.neutral)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(scheme.name)
                            .font(.callout.weight(.medium))
                        Text(schemeSummaryText(for: scheme))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    chosenSchemeID = scheme.id
                }
                .tag(scheme.id)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("方案 \(scheme.name)，包含 \(scheme.references.count) 个角色")
            }
            .listStyle(.inset)
            .frame(minHeight: 150, maxHeight: 240)
            .clipShape(RoundedRectangle(cornerRadius: AuraRadius.sm, style: .continuous))

            HStack {
                Spacer()
                Button("取消") {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)
                .auraGlassButtonStyle(prominent: false)

                Button("导入所选方案") {
                    if let scheme = selection.schemes.first(where: { $0.id == chosenSchemeID }) {
                        onConfirm(scheme)
                    }
                }
                .disabled(selection.schemes.first(where: { $0.id == chosenSchemeID }) == nil)
                .keyboardShortcut(.defaultAction)
                .auraGlassButtonStyle(prominent: true)
            }
        }
        .padding(AuraSpacing.lg + AuraSpacing.xs)
        .frame(width: 460)
        .auraWindowGlassBackground()
    }

    private func schemeSummaryText(for scheme: InfScheme) -> String {
        let coreRoles = CursorRole.coreApplicableRoles.filter { role in
            scheme.references.contains(where: { $0.role == role })
        }
        let suffix = coreRoles.isEmpty
            ? "（不含核心可应用角色）"
            : "（含" + coreRoles.map(\.shortBadgeName).joined(separator: "、") + "）"
        return "识别到 \(scheme.references.count) 个角色引用\(suffix)"
    }
}
