import AppKit
import SwiftUI

private enum RecorderTarget: Equatable {
    case global(GlobalHotkeyAction)
    case scheme(UUID)
}

/// 管理快捷键录制态的局部事件监听器，确保 `deinit` 与显式退出双保险清理 monitor 并恢复全局热键。
@MainActor
private final class HotkeyRecorderSession: ObservableObject {
    @Published private(set) var recordingTarget: RecorderTarget?
    @Published private(set) var liveModifierPreview: String = ""
    @Published var feedbackMessage: String?
    @Published var isFeedbackError: Bool = false

    weak var hostWindow: NSWindow?
    private nonisolated(unsafe) var keyDownMonitor: Any?
    private nonisolated(unsafe) var flagsMonitor: Any?
    private nonisolated(unsafe) var isSuspendedBySession = false

    deinit {
        nonisolated(unsafe) let kd = keyDownMonitor
        nonisolated(unsafe) let fl = flagsMonitor
        let shouldResume = isSuspendedBySession
        let cleanup: @Sendable () -> Void = {
            if let kd { NSEvent.removeMonitor(kd) }
            if let fl { NSEvent.removeMonitor(fl) }
            if shouldResume {
                Task { @MainActor in
                    CursorController.shared.setGlobalHotkeysSuspended(false)
                }
            }
        }
        if Thread.isMainThread {
            cleanup()
        } else {
            DispatchQueue.main.async(execute: cleanup)
        }
    }

    func start(for target: RecorderTarget, controller: CursorController) {
        stop(controller: controller, resumeHotkeys: false)
        recordingTarget = target
        liveModifierPreview = GlobalHotkeyShortcut.modifierSymbols(
            for: Self.carbonModifiers(from: NSEvent.modifierFlags)
        )
        feedbackMessage = nil
        isFeedbackError = false

        if !isSuspendedBySession {
            isSuspendedBySession = true
            controller.setGlobalHotkeysSuspended(true)
        }

        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self, self.recordingTarget == target else { return event }
            let carbonMods = Self.carbonModifiers(from: event.modifierFlags)
            self.liveModifierPreview = GlobalHotkeyShortcut.modifierSymbols(for: carbonMods)
            return event
        }

        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak controller] event in
            guard let self, let controller, self.recordingTarget == target else { return event }
            if event.isARepeat {
                return nil
            }
            let keyCode = UInt32(event.keyCode)
            if keyCode == GlobalHotkeyShortcut.escapeKeyCode {
                self.stop(controller: controller, resumeHotkeys: true)
                return nil
            }
            let carbonMods = Self.carbonModifiers(from: event.modifierFlags)
            let candidate = GlobalHotkeyShortcut(keyCode: keyCode, carbonModifiers: carbonMods)
            self.stop(controller: controller, resumeHotkeys: true)

            switch target {
            case .global(let action):
                if let error = controller.updateGlobalHotkey(candidate, for: action) {
                    self.feedbackMessage = error
                    self.isFeedbackError = true
                } else {
                    self.feedbackMessage = "已更新「\(action.displayName)」为 \(candidate.displayString)。"
                    self.isFeedbackError = false
                }
            case .scheme(let schemeID):
                let schemeName = controller.savedSchemes.first(where: { $0.id == schemeID })?.name ?? "所选方案"
                if let error = controller.updateSchemeHotkey(candidate, for: schemeID) {
                    self.feedbackMessage = error
                    self.isFeedbackError = true
                } else {
                    self.feedbackMessage = "已将方案「\(schemeName)」直达快捷键设为 \(candidate.displayString)。"
                    self.isFeedbackError = false
                }
            }
            return nil
        }
    }

    func stop(controller: CursorController, resumeHotkeys: Bool = true) {
        if let keyDownMonitor {
            NSEvent.removeMonitor(keyDownMonitor)
            self.keyDownMonitor = nil
        }
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
            self.flagsMonitor = nil
        }
        recordingTarget = nil
        liveModifierPreview = ""
        if resumeHotkeys && isSuspendedBySession {
            isSuspendedBySession = false
            controller.setGlobalHotkeysSuspended(false)
        } else if !resumeHotkeys && !controller.preferences.globalHotkeysEnabled {
            isSuspendedBySession = false
        }
    }

    func markUnsuspendedByExternalApply() {
        isSuspendedBySession = false
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        let relevant = flags.intersection(.deviceIndependentFlagsMask)
        var result: UInt32 = 0
        if relevant.contains(.command) { result |= GlobalHotkeyShortcut.cmdFlag }
        if relevant.contains(.option) { result |= GlobalHotkeyShortcut.optionFlag }
        if relevant.contains(.shift) { result |= GlobalHotkeyShortcut.shiftFlag }
        if relevant.contains(.control) { result |= GlobalHotkeyShortcut.controlFlag }
        return result
    }
}

private struct SheetWindowAccessor: NSViewRepresentable {
    let onResolve: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { [weak view] in
            onResolve(view?.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { [weak nsView] in
            onResolve(nsView?.window)
        }
    }
}

struct GlobalHotkeysSheet: View {
    @ObservedObject private var controller = CursorController.shared
    @StateObject private var recorder = HotkeyRecorderSession()
    @Environment(\.dismiss) private var dismiss

    private var hasCustomSystemBindings: Bool {
        controller.preferences.emergencyRestoreHotkey != .defaultEmergencyRestore
            || controller.preferences.cycleSchemeHotkey != .defaultCycleScheme
    }

    private var hasAnySchemeHotkeys: Bool {
        controller.savedSchemes.contains { $0.hotkey != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.md) {
            AuraSheetHeader(
                title: "自定义全局快捷键",
                subtitle: "基于原生 Carbon 全局热键与窗口内局部按键捕获，无需额外系统权限。",
                icon: "command.square",
                iconTint: AuraPalette.primaryAccent,
                trailing: {
                    Toggle("启用全局热键", isOn: Binding(
                        get: { controller.preferences.globalHotkeysEnabled },
                        set: { enabled in
                            recorder.stop(controller: controller, resumeHotkeys: false)
                            recorder.markUnsuspendedByExternalApply()
                            controller.setGlobalHotkeysEnabled(enabled)
                            recorder.feedbackMessage = nil
                        }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            )

            if let feedbackMessage = recorder.feedbackMessage {
                AuraBannerCard(
                    icon: recorder.isFeedbackError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                    tint: recorder.isFeedbackError ? AuraPalette.warning : AuraPalette.success,
                    text: feedbackMessage,
                    style: .tinted(recorder.isFeedbackError ? AuraPalette.warning : AuraPalette.success)
                )
            }

            ScrollView {
                VStack(alignment: .leading, spacing: AuraSpacing.md) {
                    VStack(alignment: .leading, spacing: AuraSpacing.sm) {
                        Text("系统级动作")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(GlobalHotkeyAction.allCases) { action in
                            actionRow(action)
                        }
                    }

                    VStack(alignment: .leading, spacing: AuraSpacing.sm) {
                        HStack {
                            Text("已保存方案直达快捷键")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if hasAnySchemeHotkeys {
                                Button("清除全部方案快捷键") {
                                    recorder.stop(controller: controller, resumeHotkeys: true)
                                    controller.clearAllSchemeHotkeys()
                                    recorder.feedbackMessage = "已清除全部方案直达快捷键。"
                                    recorder.isFeedbackError = false
                                }
                                .font(.caption)
                                .buttonStyle(.borderless)
                            }
                        }

                        if controller.savedSchemes.isEmpty {
                            HStack(spacing: AuraSpacing.sm) {
                                Image(systemName: "square.stack.3d.up")
                                    .foregroundStyle(.secondary)
                                Text("暂无已保存方案。可在主界面“方案”菜单保存当前配置后，在此为其绑定直达快捷键。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(AuraSpacing.md)
                            .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
                        } else {
                            ForEach(controller.savedSchemes) { scheme in
                                schemeRow(scheme)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            Text("提示：点击快捷键胶囊后直接按下新组合键；非功能键需至少包含 ⌘、⌥ 或 ⌃ 之一，按 Esc 取消录制。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("恢复默认系统热键") {
                    recorder.stop(controller: controller, resumeHotkeys: false)
                    recorder.markUnsuspendedByExternalApply()
                    if let error = controller.resetAllGlobalHotkeys() {
                        recorder.feedbackMessage = error
                        recorder.isFeedbackError = true
                    } else {
                        recorder.feedbackMessage = controller.lifecycleNotice ?? "已恢复默认系统全局快捷键。"
                        recorder.isFeedbackError = false
                    }
                }
                .auraGlassButtonStyle(prominent: false)
                .disabled(!hasCustomSystemBindings && (!controller.preferences.globalHotkeysEnabled || controller.hotkeyRegistrationResult.allRegistered))

                Spacer()

                if recorder.recordingTarget == nil {
                    Button("完成") {
                        recorder.stop(controller: controller, resumeHotkeys: true)
                        dismiss()
                    }
                    .auraGlassButtonStyle(prominent: true)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("完成") {
                        recorder.stop(controller: controller, resumeHotkeys: true)
                        dismiss()
                    }
                    .auraGlassButtonStyle(prominent: true)
                }
            }
        }
        .padding(AuraSpacing.lg + 2)
        .frame(width: 540, height: 500)
        .auraWindowGlassBackground()
        .background(
            SheetWindowAccessor { window in
                recorder.hostWindow = window
            }
        )
        .onChange(of: controller.savedSchemes) { _, newSchemes in
            if case .scheme(let targetID) = recorder.recordingTarget,
               !newSchemes.contains(where: { $0.id == targetID }) {
                recorder.stop(controller: controller, resumeHotkeys: true)
            }
        }
        .onDisappear {
            recorder.stop(controller: controller, resumeHotkeys: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            recorder.stop(controller: controller, resumeHotkeys: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
            guard let resignedWindow = notification.object as? NSWindow,
                  let hostWindow = recorder.hostWindow,
                  resignedWindow === hostWindow else { return }
            recorder.stop(controller: controller, resumeHotkeys: true)
        }
    }

    private func actionRow(_ action: GlobalHotkeyAction) -> some View {
        let shortcut = controller.hotkeyShortcut(for: action)
        let target = RecorderTarget.global(action)
        let isRecording = recorder.recordingTarget == target
        let isDefault = shortcut == action.defaultShortcut
        let isRegistered = controller.hotkeyRegistrationResult.isRegistered(for: action)

        return HStack(spacing: AuraSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(action.displayName)
                        .font(.callout.weight(.medium))
                    statusBadge(enabled: controller.preferences.globalHotkeysEnabled, isRegistered: isRegistered)
                }
                Text(action.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: AuraSpacing.sm)

            Button {
                if isRecording {
                    recorder.stop(controller: controller, resumeHotkeys: true)
                } else {
                    recorder.start(for: target, controller: controller)
                }
            } label: {
                Text(recorderLabel(isRecording: isRecording, shortcut: shortcut))
                    .font(.system(.callout, design: .monospaced).weight(.semibold))
                    .foregroundStyle(isRecording ? AuraPalette.primaryAccent : .primary)
                    .frame(minWidth: 118)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .auraGlassCard(
                cornerRadius: AuraRadius.sm,
                style: isRecording ? .tinted(AuraPalette.primaryAccent) : .subtle
            )
            .accessibilityLabel(isRecording ? "正在录制\(action.displayName)快捷键，按 Esc 取消" : "\(action.displayName)当前快捷键 \(shortcut.displayString)，点击修改")

            Button {
                recorder.stop(controller: controller, resumeHotkeys: true)
                if let error = controller.resetGlobalHotkey(for: action) {
                    recorder.feedbackMessage = error
                    recorder.isFeedbackError = true
                } else {
                    recorder.feedbackMessage = "已恢复「\(action.displayName)」为默认 \(action.defaultShortcut.displayString)。"
                    recorder.isFeedbackError = false
                }
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .help("恢复默认（\(action.defaultShortcut.displayString)）")
            .disabled(isDefault && (!controller.preferences.globalHotkeysEnabled || isRegistered))
            .opacity((isDefault && (!controller.preferences.globalHotkeysEnabled || isRegistered)) ? 0.35 : 1.0)
        }
        .padding(AuraSpacing.md)
        .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
    }

    private func schemeRow(_ scheme: SavedCursorScheme) -> some View {
        let target = RecorderTarget.scheme(scheme.id)
        let isRecording = recorder.recordingTarget == target
        let isRegistered = controller.hotkeyRegistrationResult.isSchemeRegistered(scheme.id)

        return HStack(spacing: AuraSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(scheme.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    schemeStatusBadge(
                        enabled: controller.preferences.globalHotkeysEnabled,
                        hasShortcut: scheme.hotkey != nil,
                        isRegistered: isRegistered
                    )
                }
                Text("包含 \(scheme.roleCount) 个已配置角色")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: AuraSpacing.sm)

            Button {
                if isRecording {
                    recorder.stop(controller: controller, resumeHotkeys: true)
                } else {
                    recorder.start(for: target, controller: controller)
                }
            } label: {
                Text(recorderLabel(isRecording: isRecording, shortcut: scheme.hotkey))
                    .font(.system(.callout, design: .monospaced).weight(.semibold))
                    .foregroundStyle(isRecording ? AuraPalette.primaryAccent : (scheme.hotkey == nil ? .secondary : .primary))
                    .frame(minWidth: 118)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .auraGlassCard(
                cornerRadius: AuraRadius.sm,
                style: isRecording ? .tinted(AuraPalette.primaryAccent) : .subtle
            )

            Button {
                recorder.stop(controller: controller, resumeHotkeys: true)
                if let error = controller.updateSchemeHotkey(nil, for: scheme.id) {
                    recorder.feedbackMessage = error
                    recorder.isFeedbackError = true
                } else {
                    recorder.feedbackMessage = "已清除方案「\(scheme.name)」的直达快捷键。"
                    recorder.isFeedbackError = false
                }
            } label: {
                Image(systemName: "xmark.circle")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .help("清除此方案快捷键")
            .disabled(scheme.hotkey == nil)
            .opacity(scheme.hotkey == nil ? 0.35 : 1.0)
        }
        .padding(AuraSpacing.md)
        .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
    }

    @ViewBuilder
    private func statusBadge(enabled: Bool, isRegistered: Bool) -> some View {
        if !enabled {
            badgePill("已暂停", color: .secondary, bgOpacity: 0.12)
        } else if isRegistered {
            badgePill("已生效", color: AuraPalette.success, bgOpacity: 0.14)
        } else {
            badgePill("被占用", color: AuraPalette.warning, bgOpacity: 0.16)
        }
    }

    @ViewBuilder
    private func schemeStatusBadge(enabled: Bool, hasShortcut: Bool, isRegistered: Bool) -> some View {
        if !hasShortcut {
            badgePill("未绑定", color: .secondary, bgOpacity: 0.10)
        } else if !enabled {
            badgePill("已暂停", color: .secondary, bgOpacity: 0.12)
        } else if isRegistered {
            badgePill("已生效", color: AuraPalette.success, bgOpacity: 0.14)
        } else {
            badgePill("被占用", color: AuraPalette.warning, bgOpacity: 0.16)
        }
    }

    private func badgePill(_ text: String, color: Color, bgOpacity: Double) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(bgOpacity), in: Capsule())
    }

    private func recorderLabel(isRecording: Bool, shortcut: GlobalHotkeyShortcut?) -> String {
        if isRecording {
            return recorder.liveModifierPreview.isEmpty ? "请按键…" : "\(recorder.liveModifierPreview)…"
        }
        return shortcut?.displayString ?? "未绑定"
    }
}
