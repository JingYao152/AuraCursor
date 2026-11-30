import SwiftUI

/// Design tokens aligned with `.stitch/DESIGN.md` (AuraCursor Precision Glass Studio).
enum AuraSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum AuraRadius {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 14
    static let lg: CGFloat = 18
}

enum AuraPalette {
    static let primaryAccent = Color.accentColor
    static let vectorAccent = Color(red: 0.545, green: 0.361, blue: 0.965) // #8B5CF6 Vector Violet
    static let success = Color.green
    static let warning = Color.orange
    static let danger = Color.red
    static let neutral = Color.secondary
}

struct AuraBadge: View {
    let text: String
    let tint: Color
    var capsule: Bool = true
    var fontWeight: Font.Weight = .medium

    var body: some View {
        Text(text)
            .font(.caption2.weight(fontWeight))
            .foregroundStyle(tint)
            .padding(.horizontal, capsule ? 7 : 5)
            .padding(.vertical, 2)
            .background(
                tint.opacity(0.14),
                in: capsule
                    ? AnyShape(Capsule())
                    : AnyShape(RoundedRectangle(cornerRadius: AuraRadius.xs - 2, style: .continuous))
            )
            .fixedSize(horizontal: true, vertical: false)
    }
}

struct AuraBannerCard<Actions: View>: View {
    let icon: String
    let tint: Color
    let text: String
    let style: GlassSurfaceStyle
    var onDismiss: (() -> Void)?
    @ViewBuilder let actions: () -> Actions

    init(
        icon: String,
        tint: Color,
        text: String,
        style: GlassSurfaceStyle = .subtle,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder actions: @escaping () -> Actions = { EmptyView() }
    ) {
        self.icon = icon
        self.tint = tint
        self.text = text
        self.style = style
        self.onDismiss = onDismiss
        self.actions = actions
    }

    var body: some View {
        HStack(spacing: AuraSpacing.sm + 2) {
            Image(systemName: icon)
                .foregroundStyle(tint)
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: AuraSpacing.sm)
            actions()
            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("关闭提示")
            }
        }
        .padding(.horizontal, AuraSpacing.md)
        .padding(.vertical, AuraSpacing.sm + 2)
        .auraGlassCard(cornerRadius: AuraRadius.sm + 2, style: style)
    }
}
