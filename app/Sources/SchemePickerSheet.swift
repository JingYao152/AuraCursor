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
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "folder.badge.questionmark")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("选择要导入的指针方案")
                        .font(.headline)
                    Text("“\(selection.folderName)” 中的 \(selection.inspection.infFileName) 包含 \(selection.schemes.count) 个方案，请选择一个导入（不会合并多个方案）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            List(selection.schemes, selection: $chosenSchemeID) { scheme in
                HStack(spacing: 10) {
                    Image(systemName: chosenSchemeID == scheme.id ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(chosenSchemeID == scheme.id ? Color.accentColor : Color.secondary)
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
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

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
        .padding(20)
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
