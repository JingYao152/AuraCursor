import SwiftUI

struct FirstLaunchDisclosureView: View {
    let isFirstLaunch: Bool
    let onAcknowledge: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let _ = locale
        VStack(alignment: .leading, spacing: AuraSpacing.lg + 2) {
            AuraSheetHeader(
                title: AuraL10n.sheets("sheets.disclosure.title"),
                subtitle: AuraL10n.sheets("sheets.disclosure.subtitle"),
                icon: "cursorarrow.rays",
                iconTint: AuraPalette.primaryAccent
            )

            ViewThatFits(in: .vertical) {
                disclosureCard
                ScrollView(.vertical) {
                    disclosureCard
                }
                .frame(maxHeight: 460)
            }

            HStack {
                Text(AuraL10n.sheets("sheets.disclosure.footer_note"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: AuraSpacing.md)
                Button(isFirstLaunch
                       ? AuraL10n.sheets("sheets.disclosure.acknowledge_first_launch")
                       : AuraL10n.sheets("sheets.common.close")) {
                    onAcknowledge()
                }
                .keyboardShortcut(.defaultAction)
                .auraGlassButtonStyle(prominent: true)
            }
        }
        .padding(AuraSpacing.xl - 2)
        .frame(width: 540)
        .auraWindowGlassBackground()
    }

    private var disclosureCard: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.md) {
            disclosureRow(
                icon: "cursorarrow.click.2",
                color: AuraPalette.primaryAccent,
                title: AuraL10n.sheets("sheets.disclosure.row_scope.title"),
                body: AuraL10n.sheets("sheets.disclosure.row_scope.body")
            )

            disclosureRow(
                icon: "arrow.uturn.backward.circle.fill",
                color: AuraPalette.success,
                title: AuraL10n.sheets("sheets.disclosure.row_recovery.title"),
                body: AuraL10n.sheets("sheets.disclosure.row_recovery.body")
            )

            disclosureRow(
                icon: "lock.shield.fill",
                color: AuraPalette.info,
                title: AuraL10n.sheets("sheets.disclosure.row_privacy.title"),
                body: AuraL10n.sheets("sheets.disclosure.row_privacy.body")
            )

            disclosureRow(
                icon: "exclamationmark.triangle.fill",
                color: AuraPalette.warning,
                title: AuraL10n.sheets("sheets.disclosure.row_fallback.title"),
                body: AuraL10n.sheets("sheets.disclosure.row_fallback.body")
            )

            disclosureRow(
                icon: "display.2",
                color: AuraPalette.info,
                title: AuraL10n.sheets("sheets.disclosure.row_recording.title"),
                body: AuraL10n.sheets("sheets.disclosure.row_recording.body")
            )
        }
        .padding(AuraSpacing.md)
        .auraGlassCard(cornerRadius: AuraRadius.md, style: .subtle)
    }

    private func disclosureRow(icon: String, color: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: AuraSpacing.sm + 2) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(color)
                .frame(width: 22, alignment: .center)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(body)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
