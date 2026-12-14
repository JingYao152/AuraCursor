import SwiftUI

struct SchemePickerSheet: View {
    let selection: PendingSchemeSelection
    let onConfirm: (InfScheme) -> Void
    let onCancel: () -> Void

    @Environment(\.locale) private var locale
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
        let _ = locale
        let subtitleKey = selection.schemes.count == 1
            ? "sheets.scheme_picker.subtitle.one"
            : "sheets.scheme_picker.subtitle.other"
        VStack(alignment: .leading, spacing: AuraSpacing.lg) {
            AuraSheetHeader(
                title: AuraL10n.sheets("sheets.scheme_picker.title"),
                subtitle: AuraL10n.sheets(subtitleKey, selection.folderName, selection.inspection.infFileName, selection.schemes.count),
                icon: "folder.badge.questionmark",
                iconTint: AuraPalette.primaryAccent,
                titleFont: .headline
            )

            List(selection.schemes, selection: $chosenSchemeID) { scheme in
                let rowA11yKey = scheme.references.count == 1
                    ? "sheets.scheme_picker.a11y.row.one"
                    : "sheets.scheme_picker.a11y.row.other"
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
                .accessibilityLabel(AuraL10n.sheets(rowA11yKey, scheme.name, scheme.references.count))
            }
            .listStyle(.inset)
            .frame(minHeight: 150, maxHeight: 240)
            .clipShape(RoundedRectangle(cornerRadius: AuraRadius.sm, style: .continuous))

            HStack {
                Spacer()
                Button(AuraL10n.sheets("sheets.common.cancel")) {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)
                .auraGlassButtonStyle(prominent: false)

                Button(AuraL10n.sheets("sheets.scheme_picker.confirm_button")) {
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
        let refCount = scheme.references.count
        if coreRoles.isEmpty {
            let key = refCount == 1
                ? "sheets.scheme_picker.summary_no_core.one"
                : "sheets.scheme_picker.summary_no_core.other"
            return AuraL10n.sheets(key, refCount)
        }
        let joined = coreRoles.map(\.shortBadgeName).joined(separator: AuraL10n.sheets("sheets.separator.list"))
        let key = refCount == 1
            ? "sheets.scheme_picker.summary_with_core.one"
            : "sheets.scheme_picker.summary_with_core.other"
        return AuraL10n.sheets(key, refCount, joined)
    }
}
