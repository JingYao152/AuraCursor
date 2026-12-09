import SwiftUI

enum GlassSurfaceStyle {
    case regular
    case subtle
    case prominent
    case tinted(Color)
}

struct GlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    let style: GlassSurfaceStyle
    let shape: S
    let interactive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(fallbackSolidColor, in: shape)
                .overlay(
                    shape.strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
                )
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                content
                    .glassEffect(nativeGlass, in: shape)
            } else {
                materialFallback(content)
            }
            #else
            materialFallback(content)
            #endif
        }
    }

    private func materialFallback(_ content: Content) -> some View {
        content
            .background(materialStyle, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.18 : 0.65),
                            Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.08)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.08),
                radius: 10,
                x: 0,
                y: 4
            )
    }

    private var fallbackSolidColor: Color {
        switch style {
        case .tinted(let color):
            return color.opacity(0.18)
        case .prominent:
            return Color(nsColor: .controlBackgroundColor)
        case .regular, .subtle:
            return Color(nsColor: .windowBackgroundColor)
        }
    }

    private var materialStyle: Material {
        switch style {
        case .subtle:
            return .ultraThinMaterial
        case .regular, .tinted:
            return .thinMaterial
        case .prominent:
            return .regularMaterial
        }
    }

    #if compiler(>=6.2)
    @available(macOS 26.0, *)
    private var nativeGlass: Glass {
        let base: Glass
        switch style {
        case .regular, .prominent:
            base = .regular
        case .subtle:
            base = .clear
        case .tinted(let color):
            base = .regular.tint(color)
        }
        return interactive ? base.interactive() : base
    }
    #endif
}

struct AuraGlassContainer<Content: View>: View {
    let spacing: CGFloat?
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

struct WindowGlassBackgroundModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(Color(nsColor: .windowBackgroundColor))
        } else {
            content
                .containerBackground(.ultraThinMaterial, for: .window)
        }
    }
}

struct CheckerboardBackground: View {
    var tileSize: CGFloat = 10
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let light = colorScheme == .dark
                ? Color(white: 0.20)
                : Color(white: 0.95)
            let dark = colorScheme == .dark
                ? Color(white: 0.14)
                : Color(white: 0.86)

            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(light))

            let cols = Int(ceil(size.width / tileSize))
            let rows = Int(ceil(size.height / tileSize))
            var path = Path()
            for row in 0..<rows {
                for col in 0..<cols where (row + col).isMultiple(of: 2) {
                    path.addRect(CGRect(
                        x: CGFloat(col) * tileSize,
                        y: CGFloat(row) * tileSize,
                        width: tileSize,
                        height: tileSize
                    ))
                }
            }
            context.fill(path, with: .color(dark))
        }
    }
}

extension View {
    func auraGlassSurface<S: InsettableShape>(
        style: GlassSurfaceStyle = .regular,
        interactive: Bool = false,
        in shape: S
    ) -> some View {
        modifier(GlassSurfaceModifier(style: style, shape: shape, interactive: interactive))
    }

    func auraGlassCard(
        cornerRadius: CGFloat = AuraRadius.md,
        style: GlassSurfaceStyle = .subtle,
        interactive: Bool = false
    ) -> some View {
        auraGlassSurface(
            style: style,
            interactive: interactive,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
    }

    func auraWindowGlassBackground() -> some View {
        modifier(WindowGlassBackgroundModifier())
    }

    @ViewBuilder
    func auraGlassButtonStyle(prominent: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
        #else
        if prominent {
            self.buttonStyle(.borderedProminent)
        } else {
            self.buttonStyle(.bordered)
        }
        #endif
    }
}
