import AppKit
import SwiftUI

enum PlaygroundBackdrop: String, CaseIterable, Identifiable {
    case light
    case dark
    case checkerboard

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .light:
            return AuraL10n.shell("shell.playground.backdrop.light")
        case .dark:
            return AuraL10n.shell("shell.playground.backdrop.dark")
        case .checkerboard:
            return AuraL10n.shell("shell.playground.backdrop.checkerboard")
        }
    }
}

struct CursorPlaygroundView: View {
    let item: ImportedCursor
    let isApplied: Bool
    var isMirrored: Bool = false
    let onCalibrate: () -> Void

    private var displayHotspot: CGPoint {
        isMirrored
            ? CursorMirrorTransform.mirroredHotspot(item.hotspot, logicalWidth: CGFloat(item.asset.width))
            : item.hotspot
    }

    @State private var backdrop: PlaygroundBackdrop = .dark
    @State private var showLoupeOverlay = true
    @State private var isHoveringStage = false
    @State private var simulatedButtonClicks = 0
    @State private var isSimulatedButtonHovered = false
    @State private var isSimulatedTextHovered = false

    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.locale) private var locale

    var body: some View {
        let _ = locale
        VStack(spacing: AuraSpacing.sm + 2) {
            stageHeaderBar
            stageCanvas
        }
    }

    private var stageHeaderBar: some View {
        AuraGlassContainer(spacing: AuraSpacing.sm + 2) {
            HStack(spacing: AuraSpacing.sm + 2) {
                HStack(spacing: AuraSpacing.xs + 3) {
                    AuraStatusDot(
                        color: isHoveringStage ? AuraPalette.success : AuraPalette.neutral.opacity(0.5),
                        size: 8,
                        glowing: isHoveringStage
                    )
                    Text(
                        isHoveringStage
                            ? AuraL10n.shell("shell.playground.status.hovering")
                            : AuraL10n.shell("shell.playground.status.idle")
                    )
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, AuraSpacing.md)
                .padding(.vertical, AuraSpacing.xs + 2)
                .auraGlassSurface(
                    style: isHoveringStage ? .tinted(AuraPalette.success) : .subtle,
                    in: Capsule()
                )

                Spacer(minLength: AuraSpacing.sm)

                Picker(AuraL10n.shell("shell.playground.backdrop_label"), selection: $backdrop) {
                    ForEach(PlaygroundBackdrop.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(minWidth: 184)
                .fixedSize(horizontal: true, vertical: false)

                Toggle(isOn: $showLoupeOverlay) {
                    Label(AuraL10n.shell("shell.playground.loupe_toggle"), systemImage: "scope")
                        .font(.callout)
                        .lineLimit(1)
                }
                .toggleStyle(.button)
                .fixedSize(horizontal: true, vertical: false)
                .auraGlassButtonStyle(prominent: showLoupeOverlay)
            }
        }
    }

    private var stageCanvas: some View {
        ZStack {
            stageBackdropView

            CursorPlaygroundHostView(
                cursorID: item.id,
                asset: item.asset,
                hotspot: displayHotspot,
                isMirrored: isMirrored,
                animationSpeed: item.animationSpeed,
                visualEffect: item.visualEffect
            ) { hovering in
                withAnimation(.easeOut(duration: 0.15)) {
                    isHoveringStage = hovering
                }
            }

            VStack(spacing: 10) {
                HStack {
                    Text(AuraL10n.shell("shell.playground.stage_title"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(usesDarkForeground ? Color.white.opacity(0.55) : Color.black.opacity(0.48))
                    Spacer()
                    stageCornerBadge
                }

                Spacer(minLength: 2)

                HStack(alignment: .center, spacing: 14) {
                    simulatedControlsCard
                    TargetBullseyeView(
                        size: 108,
                        isDarkSurface: usesDarkForeground
                    )
                }

                Spacer(minLength: 2)

                if showLoupeOverlay {
                    HStack {
                        loupeOverlayCard
                        Spacer()
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(AuraSpacing.md)
            .environment(\.colorScheme, usesDarkForeground ? .dark : .light)
        }
        .frame(maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: AuraRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AuraRadius.lg, style: .continuous)
                .strokeBorder(
                    isHoveringStage
                        ? AuraPalette.primaryAccent.opacity(0.55)
                        : Color.primary.opacity(0.12),
                    lineWidth: isHoveringStage ? 1.5 : 1
                )
        )
        .shadow(color: Color.black.opacity(0.10), radius: 14, x: 0, y: 6)
        .animation(.easeInOut(duration: 0.18), value: showLoupeOverlay)
        .animation(.easeInOut(duration: 0.18), value: backdrop)
    }

    private var usesDarkForeground: Bool {
        switch backdrop {
        case .dark:
            return true
        case .light:
            return false
        case .checkerboard:
            return systemColorScheme == .dark
        }
    }

    @ViewBuilder
    private var stageBackdropView: some View {
        switch backdrop {
        case .light:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.96, green: 0.97, blue: 0.99),
                        Color(red: 0.90, green: 0.93, blue: 0.97)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color.accentColor.opacity(0.10), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 360
                )
            }
        case .dark:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.07, green: 0.08, blue: 0.11),
                        Color(red: 0.11, green: 0.13, blue: 0.18)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color.accentColor.opacity(0.18), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 380
                )
            }
        case .checkerboard:
            CheckerboardBackground(tileSize: 14)
        }
    }

    private var simulatedControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Circle().fill(Color.red.opacity(0.85)).frame(width: 8, height: 8)
                Circle().fill(Color.yellow.opacity(0.85)).frame(width: 8, height: 8)
                Circle().fill(Color.green.opacity(0.85)).frame(width: 8, height: 8)
                Text(AuraL10n.shell("shell.playground.sim_card.title"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }

            Button {
                simulatedButtonClicks += 1
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "cursorarrow.click.2")
                    Text(simulatedButtonLabel)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            isSimulatedButtonHovered
                                ? Color.accentColor.opacity(0.26)
                                : Color.primary.opacity(0.08)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isSimulatedButtonHovered
                                ? Color.accentColor.opacity(0.75)
                                : Color.primary.opacity(0.14),
                            lineWidth: 1
                        )
                )
                .scaleEffect(isSimulatedButtonHovered ? 1.015 : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.75), value: isSimulatedButtonHovered)
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isSimulatedButtonHovered = hovering
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(AuraL10n.shell("shell.playground.sim_text.label"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Text(AuraL10n.shell("shell.playground.sim_text.placeholder"))
                        .font(.callout)
                        .lineLimit(1)
                    Rectangle()
                        .fill(Color.accentColor)
                        .frame(width: 1.5, height: 14)
                        .opacity(isSimulatedTextHovered ? 1 : 0.45)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isSimulatedTextHovered
                                ? Color.accentColor.opacity(0.7)
                                : Color.primary.opacity(0.12),
                            lineWidth: 1
                        )
                )
                .onHover { hovering in
                    isSimulatedTextHovered = hovering
                }
            }
        }
        .padding(AuraSpacing.md)
        .frame(minWidth: 230, maxWidth: 280)
        .auraGlassCard(cornerRadius: AuraRadius.md, style: .regular)
    }

    private var simulatedButtonLabel: String {
        if simulatedButtonClicks == 0 {
            return AuraL10n.shell("shell.playground.sim_button.idle")
        }
        let key = simulatedButtonClicks == 1
            ? "shell.playground.sim_button.clicked.one"
            : "shell.playground.sim_button.clicked.other"
        return AuraL10n.shell(key, simulatedButtonClicks)
    }

    private var loupeOverlayCard: some View {
        HStack(spacing: AuraSpacing.md) {
            ZStack {
                CheckerboardBackground(tileSize: 6)
                CursorAssetPreviewView(
                    asset: item.asset,
                    animationSpeed: item.animationSpeed,
                    visualEffect: item.visualEffect
                )
                    .scaleEffect(x: isMirrored ? -1 : 1, y: 1)
                    .padding(6)
                GeometryReader { geo in
                    let inset: CGFloat = 6
                    let drawSide = max(1, min(geo.size.width, geo.size.height) - inset * 2)
                    let scale = drawSide / CGFloat(max(item.asset.width, item.asset.height))
                    let imageW = CGFloat(item.asset.width) * scale
                    let imageH = CGFloat(item.asset.height) * scale
                    let originX = (geo.size.width - imageW) / 2
                    let originY = (geo.size.height - imageH) / 2
                    let cx = originX + (displayHotspot.x + 0.5) * scale
                    let cy = originY + (displayHotspot.y + 0.5) * scale

                    ZStack {
                        Rectangle()
                            .fill(AuraPalette.crosshair.opacity(0.9))
                            .frame(width: 1, height: 14)
                        Rectangle()
                            .fill(AuraPalette.crosshair.opacity(0.9))
                            .frame(width: 14, height: 1)
                        Circle()
                            .stroke(Color.white, lineWidth: 1)
                            .frame(width: 5, height: 5)
                    }
                    .position(x: cx, y: cy)
                }
            }
            .frame(width: 46, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: AuraRadius.xs + 2, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AuraRadius.xs + 2, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(
                    isMirrored
                        ? AuraL10n.shell("shell.playground.loupe.title_mirrored")
                        : AuraL10n.shell("shell.playground.loupe.title")
                )
                    .font(.caption.weight(.semibold))
                Text(
                    AuraL10n.shell(
                        "shell.playground.loupe.coords",
                        String(Int(displayHotspot.x)),
                        String(Int(displayHotspot.y)),
                        String(item.asset.width),
                        String(item.asset.height)
                    )
                )
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Button(AuraL10n.shell("shell.playground.loupe.calibrate"), action: onCalibrate)
                .font(.caption)
                .fixedSize(horizontal: true, vertical: false)
                .auraGlassButtonStyle(prominent: item.needsCalibration)
                .controlSize(.small)
        }
        .padding(AuraSpacing.sm)
        .auraGlassCard(cornerRadius: AuraRadius.sm + 2, style: .regular)
    }

    private var stageCornerBadge: some View {
        HStack(spacing: AuraSpacing.xs + 2) {
            Text(
                AuraL10n.shell(
                    "shell.common.dimensions_with_unit",
                    String(item.asset.width),
                    String(item.asset.height),
                    item.asset.isVector ? "pt" : "px"
                )
            )
            if let ani = item.asset.aniFile {
                Text("·")
                    .accessibilityHidden(true)
                Text(
                    AuraL10n.shell(
                        ani.frameCount == 1
                            ? "shell.playground.badge.frames.one"
                            : "shell.playground.badge.frames.other",
                        ani.frameCount
                    )
                )
                Text("·")
                    .accessibilityHidden(true)
                Text(
                    AuraL10n.shell(
                        "shell.common.seconds_2f",
                        Double(ani.effectiveTotalDuration(speedMultiplier: item.animationSpeed))
                    )
                )
            } else if let badge = item.asset.multiScaleBadge {
                Text("·")
                    .accessibilityHidden(true)
                Text(badge)
            } else if let cur = item.asset.curFile {
                Text("·")
                    .accessibilityHidden(true)
                Text(AuraL10n.shell("shell.playground.badge.bpp", String(cur.primary.bitsPerPixel)))
            }
        }
        .font(.caption.monospacedDigit())
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, AuraSpacing.sm + 2)
        .padding(.vertical, AuraSpacing.xs)
        .auraGlassSurface(style: .subtle, in: Capsule())
    }
}

struct TargetBullseyeView: View {
    var size: CGFloat = 120
    var isDarkSurface: Bool = true

    @State private var lastTapPoint: CGPoint?
    @State private var lastOffset: (dx: Int, dy: Int)?
    @State private var rippleScale: CGFloat = 0.2
    @State private var rippleOpacity: Double = 0
    @Environment(\.locale) private var locale

    var body: some View {
        let _ = locale
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color.primary.opacity(0.05))
                Circle()
                    .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1.5)
                Circle()
                    .strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1.5)
                    .frame(width: size * 0.62, height: size * 0.62)
                Circle()
                    .strokeBorder(Color.red.opacity(0.75), lineWidth: 1.5)
                    .frame(width: size * 0.28, height: size * 0.28)

                Rectangle()
                    .fill(Color.primary.opacity(0.20))
                    .frame(width: 1, height: size - 16)
                Rectangle()
                    .fill(Color.primary.opacity(0.20))
                    .frame(width: size - 16, height: 1)

                Circle()
                    .fill(Color.red)
                    .frame(width: 5, height: 5)

                if let tap = lastTapPoint {
                    Circle()
                        .stroke(Color.green, lineWidth: 2)
                        .frame(width: 28, height: 28)
                        .scaleEffect(rippleScale)
                        .opacity(rippleOpacity)
                        .position(tap)

                    Circle()
                        .fill(Color.green)
                        .frame(width: 5, height: 5)
                        .position(tap)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                SpatialTapGesture(coordinateSpace: .local)
                    .onEnded { value in
                        let center = size / 2
                        let dx = Int((value.location.x - center).rounded())
                        let dy = Int((value.location.y - center).rounded())
                        lastTapPoint = value.location
                        lastOffset = (dx, dy)
                        rippleScale = 0.25
                        rippleOpacity = 0.95
                        withAnimation(.easeOut(duration: 0.45)) {
                            rippleScale = 1.6
                            rippleOpacity = 0
                        }
                    }
            )

            Group {
                if let offset = lastOffset {
                    if offset.dx == 0 && offset.dy == 0 {
                        Text(AuraL10n.shell("shell.bullseye.hit"))
                            .foregroundStyle(.green)
                    } else {
                        let sx = offset.dx >= 0 ? "+\(offset.dx)" : "\(offset.dx)"
                        let sy = offset.dy >= 0 ? "+\(offset.dy)" : "\(offset.dy)"
                        Text(AuraL10n.shell("shell.bullseye.offset", sx, sy))
                    }
                } else {
                    Text(AuraL10n.shell("shell.bullseye.prompt"))
                        .foregroundStyle(.secondary)
                }
            }
            .font(.caption.monospacedDigit())
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(14)
        .auraGlassCard(cornerRadius: 14, style: .regular)
    }
}

struct CursorAssetPreviewView: View {
    let asset: CursorAsset
    var animationSpeed: Double = 1.0
    var visualEffect: CursorVisualEffect = .none

    var body: some View {
        if let ani = asset.aniFile {
            let speed = AniFile.clampedSpeed(animationSpeed)
            let styledFrames: [CGImage] = ani.frames.map { frame in
                CursorVisualEffect.apply(visualEffect, to: frame.image, frameCount: 1) ?? frame.image
            }
            let adjustedDelays = asset.frameDelays.map { max($0 / speed, 1.0 / 60.0) }
            AnimatedCursorPreview(
                frames: styledFrames,
                delays: adjustedDelays,
                width: asset.width,
                height: asset.height
            )
        } else {
            Image(nsImage: asset.makeMultiRepNSImage(visualEffect: visualEffect))
                .resizable()
                .interpolation(asset.isVector ? .high : .none)
                .scaledToFit()
        }
    }
}

struct AnimatedCursorPreview: View {
    let frames: [CGImage]
    let delays: [TimeInterval]
    let width: Int
    let height: Int

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            Image(nsImage: NSImage(
                cgImage: frames[frameIndex(at: context.date.timeIntervalSinceReferenceDate)],
                size: NSSize(width: width, height: height)
            ))
            .resizable()
            .interpolation(.none)
            .scaledToFit()
        }
    }

    private func frameIndex(at time: TimeInterval) -> Int {
        guard frames.count > 1, delays.count == frames.count else { return 0 }
        let total = delays.reduce(0, +)
        guard total > 0 else { return 0 }
        var remaining = time.truncatingRemainder(dividingBy: total)
        if remaining < 0 { remaining += total }
        for (index, delay) in delays.enumerated() {
            if remaining < delay { return index }
            remaining -= delay
        }
        return frames.count - 1
    }
}

struct CursorPlaygroundHostView: NSViewRepresentable {
    let cursorID: UUID
    let asset: CursorAsset
    let hotspot: CGPoint
    var isMirrored: Bool = false
    var animationSpeed: Double = 1.0
    var visualEffect: CursorVisualEffect = .none
    let onHoverChanged: (Bool) -> Void

    func makeNSView(context: Context) -> PlaygroundTrackingNSView {
        let view = PlaygroundTrackingNSView()
        view.onHoverChanged = onHoverChanged
        view.configure(
            cursorID: cursorID,
            asset: asset,
            hotspot: hotspot,
            isMirrored: isMirrored,
            animationSpeed: animationSpeed,
            visualEffect: visualEffect
        )
        return view
    }

    func updateNSView(_ nsView: PlaygroundTrackingNSView, context: Context) {
        nsView.onHoverChanged = onHoverChanged
        nsView.configure(
            cursorID: cursorID,
            asset: asset,
            hotspot: hotspot,
            isMirrored: isMirrored,
            animationSpeed: animationSpeed,
            visualEffect: visualEffect
        )
    }

    static func dismantleNSView(_ nsView: PlaygroundTrackingNSView, coordinator: ()) {
        nsView.teardown()
    }
}

final class PlaygroundTrackingNSView: NSView {
    var onHoverChanged: ((Bool) -> Void)?

    private var trackingArea: NSTrackingArea?
    private var cursors: [NSCursor] = []
    private var delays: [TimeInterval] = []
    private var currentFrameIndex = 0
    private var animationTimer: Timer?
    private var isHovering = false
    private var lastSignature: CursorSignature?
    private var resignKeyObserver: NSObjectProtocol?

    private struct CursorSignature: Equatable {
        let id: UUID
        let hotspotX: Int
        let hotspotY: Int
        let frameCount: Int
        let width: Int
        let height: Int
        let isMirrored: Bool
        let speedBucket: Int
        let visualEffect: CursorVisualEffect
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let resignKeyObserver {
            NotificationCenter.default.removeObserver(resignKeyObserver)
            self.resignKeyObserver = nil
        }
        guard let window else {
            stopHoveringAndRestore()
            return
        }
        resignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            self?.stopHoveringAndRestore()
        }
    }

    func configure(
        cursorID: UUID,
        asset: CursorAsset,
        hotspot: CGPoint,
        isMirrored: Bool = false,
        animationSpeed: Double = 1.0,
        visualEffect: CursorVisualEffect = .none
    ) {
        let speed = AniFile.clampedSpeed(animationSpeed)
        let clampedHotspot = CGPoint(
            x: min(max(0, Int(hotspot.x)), max(0, asset.width - 1)),
            y: min(max(0, Int(hotspot.y)), max(0, asset.height - 1))
        )
        let signature = CursorSignature(
            id: cursorID,
            hotspotX: Int(clampedHotspot.x),
            hotspotY: Int(clampedHotspot.y),
            frameCount: asset.frameCount,
            width: asset.width,
            height: asset.height,
            isMirrored: isMirrored,
            speedBucket: Int((speed * 100).rounded()),
            visualEffect: visualEffect
        )
        guard signature != lastSignature else { return }
        lastSignature = signature

        stopAnimationTimer()
        currentFrameIndex = 0

        if let ani = asset.aniFile {
            let targetSize = NSSize(width: ani.width, height: ani.height)
            cursors = ani.frames.map { frame in
                let aligned = ani.hasMixedSizes
                    ? Self.centeredImage(frame.image, width: ani.width, height: ani.height)
                    : frame.image
                let styled = CursorVisualEffect.apply(visualEffect, to: aligned, frameCount: 1) ?? aligned
                let finalCG = isMirrored ? (CursorMirrorTransform.flipHorizontally(styled) ?? styled) : styled
                let nsImage = NSImage(cgImage: finalCG, size: targetSize)
                return NSCursor(image: nsImage, hotSpot: clampedHotspot)
            }
            delays = ani.frames.map { max($0.delay / speed, 1.0 / 60.0) }
        } else {
            let nsImage = asset.makeMultiRepNSImage(mirrored: isMirrored, visualEffect: visualEffect)
            cursors = [NSCursor(image: nsImage, hotSpot: clampedHotspot)]
            delays = []
        }

        window?.invalidateCursorRects(for: self)
        if isHovering {
            applyCurrentCursor()
            scheduleNextFrameIfNeeded()
        }
    }

    func teardown() {
        if let resignKeyObserver {
            NotificationCenter.default.removeObserver(resignKeyObserver)
            self.resignKeyObserver = nil
        }
        stopHoveringAndRestore()
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if let cursor = currentCursor {
            addCursorRect(bounds, cursor: cursor)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovering = true
        onHoverChanged?(true)
        applyCurrentCursor()
        scheduleNextFrameIfNeeded()
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if isHovering {
            applyCurrentCursor()
        }
    }

    override func cursorUpdate(with event: NSEvent) {
        if isHovering {
            applyCurrentCursor()
        } else {
            super.cursorUpdate(with: event)
        }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        stopHoveringAndRestore()
    }

    private var currentCursor: NSCursor? {
        guard !cursors.isEmpty else { return nil }
        return cursors[currentFrameIndex % cursors.count]
    }

    private func applyCurrentCursor() {
        guard window?.isKeyWindow == true, let cursor = currentCursor else { return }
        cursor.set()
    }

    private func scheduleNextFrameIfNeeded() {
        stopAnimationTimer()
        guard isHovering, cursors.count > 1, delays.count == cursors.count else { return }
        let delay = delays[currentFrameIndex % delays.count]
        animationTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self, self.isHovering else { return }
            self.currentFrameIndex = (self.currentFrameIndex + 1) % self.cursors.count
            self.applyCurrentCursor()
            self.scheduleNextFrameIfNeeded()
        }
    }

    private func stopAnimationTimer() {
        animationTimer?.invalidate()
        animationTimer = nil
    }

    private func stopHoveringAndRestore() {
        stopAnimationTimer()
        if isHovering {
            isHovering = false
            onHoverChanged?(false)
        }
        NSCursor.arrow.set()
    }

    private static func centeredImage(_ image: CGImage, width: Int, height: Int) -> CGImage {
        guard image.width != width || image.height != height,
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return image
        }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        let scale = min(CGFloat(width) / CGFloat(image.width), CGFloat(height) / CGFloat(image.height))
        let drawW = CGFloat(image.width) * scale
        let drawH = CGFloat(image.height) * scale
        let rect = CGRect(
            x: (CGFloat(width) - drawW) / 2,
            y: (CGFloat(height) - drawH) / 2,
            width: drawW,
            height: drawH
        )
        context.draw(image, in: rect)
        return context.makeImage() ?? image
    }
}
