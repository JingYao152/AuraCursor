import AppKit
import SwiftUI

struct HotspotCalibrationView: View {
    let cursorID: UUID
    let asset: CursorAsset
    var isLeftHandedMode: Bool = false
    var visualEffect: CursorVisualEffect = .none
    let onSave: (CGPoint) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var hotspot: CGPoint
    @State private var showPixelGrid = true
    @State private var defaultResetNotice: String?
    @State private var keyMonitor: Any?
    @FocusState private var isCanvasFocused: Bool

    init(
        cursorID: UUID,
        asset: CursorAsset,
        initialHotspot: CGPoint,
        isLeftHandedMode: Bool = false,
        visualEffect: CursorVisualEffect = .none,
        onSave: @escaping (CGPoint) -> Void
    ) {
        self.cursorID = cursorID
        self.asset = asset
        self.isLeftHandedMode = isLeftHandedMode
        self.visualEffect = visualEffect
        self.onSave = onSave
        let clamped = Self.clamp(initialHotspot, width: asset.width, height: asset.height)
        _hotspot = State(initialValue: clamped)
    }

    private var width: Int { asset.width }
    private var height: Int { asset.height }

    var body: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.lg) {
            headerBar

            if isLeftHandedMode {
                Label("校准基于原始图像坐标系，应用到系统光标时将自动水平镜像并重算热点。", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: AuraSpacing.lg) {
                calibrationCanvas
                sideVerificationPanel
            }

            if let defaultResetNotice {
                Label(defaultResetNotice, systemImage: "info.circle.fill")
                    .font(.caption)
                    .foregroundStyle(AuraPalette.warning)
            }

            footerBar
        }
        .padding(AuraSpacing.lg + AuraSpacing.xs)
        .frame(width: 680)
        .auraWindowGlassBackground()
        .defaultFocus($isCanvasFocused, true)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                isCanvasFocused = true
            }
            installKeyMonitor()
        }
        .onDisappear {
            removeKeyMonitor()
        }
    }

    private var headerBar: some View {
        AuraSheetHeader(
            title: "热点校准工作台",
            subtitle: "点击或拖拽画布定位热点，也可用方向键 1px / Shift+方向键 10px 微调。",
            icon: "scope",
            iconTint: AuraPalette.primaryAccent,
            titleFont: .title2.bold(),
            trailing: {
                Toggle(isOn: $showPixelGrid) {
                    Label("像素网格", systemImage: "grid")
                        .font(.callout)
                }
                .toggleStyle(.button)
                .auraGlassButtonStyle(prominent: showPixelGrid)
            }
        )
    }

    private var calibrationCanvas: some View {
        GeometryReader { geometry in
            let scale = min(
                geometry.size.width / CGFloat(width),
                geometry.size.height / CGFloat(height)
            )
            let imageSize = CGSize(
                width: CGFloat(width) * scale,
                height: CGFloat(height) * scale
            )
            let origin = CGPoint(
                x: (geometry.size.width - imageSize.width) / 2,
                y: (geometry.size.height - imageSize.height) / 2
            )

            ZStack(alignment: .topLeading) {
                CheckerboardBackground(tileSize: 10)

                Image(nsImage: asset.makeMultiRepNSImage(visualEffect: visualEffect))
                    .resizable()
                    .interpolation(asset.isVector ? .high : .none)
                    .frame(width: imageSize.width, height: imageSize.height)
                    .offset(x: origin.x, y: origin.y)

                if showPixelGrid && scale >= 4 {
                    pixelGridOverlay(origin: origin, imageSize: imageSize, scale: scale)
                }

                crosshair
                    .position(
                        x: origin.x + (hotspot.x + 0.5) * scale,
                        y: origin.y + (hotspot.y + 0.5) * scale
                    )
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isCanvasFocused = true
                        defaultResetNotice = nil
                        let x = (value.location.x - origin.x) / scale
                        let y = (value.location.y - origin.y) / scale
                        hotspot = Self.clamp(CGPoint(x: Int(floor(x)), y: Int(floor(y))), width: width, height: height)
                    }
            )
        }
        .frame(width: 380, height: 340)
        .clipShape(RoundedRectangle(cornerRadius: AuraRadius.sm + 2, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AuraRadius.sm + 2, style: .continuous)
                .strokeBorder(
                    isCanvasFocused ? AuraPalette.primaryAccent.opacity(0.75) : Color.primary.opacity(0.16),
                    lineWidth: isCanvasFocused ? 1.5 : 1
                )
        )
        .focusable()
        .focused($isCanvasFocused)
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow], phases: [.down, .repeat]) { keyPress in
            let step = keyPress.modifiers.contains(.shift) ? 10 : 1
            switch keyPress.key {
            case .upArrow: nudgeHotspot(dx: 0, dy: -step)
            case .downArrow: nudgeHotspot(dx: 0, dy: step)
            case .leftArrow: nudgeHotspot(dx: -step, dy: 0)
            case .rightArrow: nudgeHotspot(dx: step, dy: 0)
            default: return .ignored
            }
            return .handled
        }
    }

    private var sideVerificationPanel: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.md) {
            VStack(alignment: .leading, spacing: AuraSpacing.xs + 2) {
                Text("当前坐标")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("(\(Int(hotspot.x)), \(Int(hotspot.y)))")
                    .font(.title3.bold().monospacedDigit())
                Text("画布尺寸 \(width) × \(height) px")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AuraSpacing.md)
            .auraGlassCard(cornerRadius: AuraRadius.sm + 2, style: .subtle)

            VStack(spacing: AuraSpacing.sm) {
                Text("即时靶心试点击")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ZStack {
                    CursorPlaygroundHostView(
                        cursorID: cursorID,
                        asset: asset,
                        hotspot: hotspot,
                        onHoverChanged: { _ in }
                    )
                    TargetBullseyeView(size: 124, isDarkSurface: false)
                }
                .frame(height: 186)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
    }

    private var footerBar: some View {
        HStack {
            Button("恢复文件默认") {
                let rawDefault = asset.defaultHotspot
                hotspot = Self.clamp(rawDefault, width: width, height: height)
                if asset.needsCalibration {
                    defaultResetNotice = "文件原始热点越界，已重置为图像中心 (\(Int(hotspot.x)), \(Int(hotspot.y)))"
                } else {
                    defaultResetNotice = "已恢复文件默认热点 (\(Int(hotspot.x)), \(Int(hotspot.y)))"
                }
            }
            .auraGlassButtonStyle(prominent: false)

            Spacer()

            Button("取消") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .auraGlassButtonStyle(prominent: false)

            Button("保存热点") {
                onSave(hotspot)
            }
            .keyboardShortcut(.defaultAction)
            .auraGlassButtonStyle(prominent: true)
        }
    }

    private func pixelGridOverlay(origin: CGPoint, imageSize: CGSize, scale: CGFloat) -> some View {
        Canvas { context, _ in
            var path = Path()
            for col in 0...width {
                let x = origin.x + CGFloat(col) * scale
                path.move(to: CGPoint(x: x, y: origin.y))
                path.addLine(to: CGPoint(x: x, y: origin.y + imageSize.height))
            }
            for row in 0...height {
                let y = origin.y + CGFloat(row) * scale
                path.move(to: CGPoint(x: origin.x, y: y))
                path.addLine(to: CGPoint(x: origin.x + imageSize.width, y: y))
            }
            context.stroke(path, with: .color(Color.primary.opacity(0.14)), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }

    private var crosshair: some View {
        ZStack {
            Circle()
                .fill(Color.red)
                .frame(width: 6, height: 6)
            Rectangle()
                .fill(Color.red)
                .frame(width: 1.5, height: 26)
            Rectangle()
                .fill(Color.red)
                .frame(width: 26, height: 1.5)
        }
        .shadow(color: .black.opacity(0.65), radius: 1.5)
        .allowsHitTesting(false)
    }

    private func nudgeHotspot(dx: Int, dy: Int) {
        defaultResetNotice = nil
        hotspot = Self.clamp(
            CGPoint(x: Int(hotspot.x) + dx, y: Int(hotspot.y) + dy),
            width: width,
            height: height
        )
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let step = event.modifierFlags.contains(.shift) ? 10 : 1
            switch event.keyCode {
            case 123: // Left
                nudgeHotspot(dx: -step, dy: 0)
                return nil
            case 124: // Right
                nudgeHotspot(dx: step, dy: 0)
                return nil
            case 125: // Down
                nudgeHotspot(dx: 0, dy: step)
                return nil
            case 126: // Up
                nudgeHotspot(dx: 0, dy: -step)
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private static func clamp(_ point: CGPoint, width: Int, height: Int) -> CGPoint {
        CGPoint(
            x: min(max(0, Int(point.x)), max(0, width - 1)),
            y: min(max(0, Int(point.y)), max(0, height - 1))
        )
    }
}
