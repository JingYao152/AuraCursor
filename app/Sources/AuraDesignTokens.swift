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
    static let info = Color.blue
    static let success = Color.green
    static let warning = Color.orange
    static let danger = Color.red
    static let crosshair = Color.red
    static let neutral = Color.secondary
}

struct AuraStatusDot: View {
    let color: Color
    var size: CGFloat = 8
    var glowing: Bool = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .shadow(color: glowing ? color.opacity(0.6) : .clear, radius: glowing ? 4 : 0)
    }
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

struct AuraSheetHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    var icon: String? = nil
    var iconTint: Color = AuraPalette.primaryAccent
    var titleFont: Font = .title3.bold()
    @ViewBuilder let trailing: () -> Trailing

    init(
        title: String,
        subtitle: String,
        icon: String? = nil,
        iconTint: Color = AuraPalette.primaryAccent,
        titleFont: Font = .title3.bold(),
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.iconTint = iconTint
        self.titleFont = titleFont
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: AuraSpacing.md) {
            if let icon {
                ZStack {
                    RoundedRectangle(cornerRadius: AuraRadius.sm, style: .continuous)
                        .fill(iconTint.opacity(0.14))
                        .frame(width: 40, height: 40)
                    Image(systemName: icon)
                        .font(.title3)
                        .foregroundStyle(iconTint)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(titleFont)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: AuraSpacing.sm)
            trailing()
        }
    }
}

struct AuraSectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    init(
        _ title: String,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: AuraSpacing.sm) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: AuraSpacing.sm)
            trailing()
        }
    }
}

struct AuraBannerCard<Actions: View>: View {
    /// 读取环境 `locale` 以建立 SwiftUI 重绘依赖（运行时随 `controller.effectiveLocale` 与 `AuraLocalizationContext` 同步切换）。
    @Environment(\.locale) private var locale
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
        let _ = locale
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
                .help(AuraL10n.shell("shell.banner.dismiss"))
                .accessibilityLabel(AuraL10n.shell("shell.banner.dismiss"))
            }
        }
        .padding(.horizontal, AuraSpacing.md)
        .padding(.vertical, AuraSpacing.sm + 2)
        .auraGlassCard(cornerRadius: AuraRadius.sm + 2, style: style)
    }
}
