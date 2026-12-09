import AppKit
import SwiftUI

/// 管理快捷键录制态的局部事件监听器，确保 `deinit` 与显式退出双保险清理 monitor 并恢复全局热键。
@MainActor
private final class HotkeyRecorderSession: ObservableObject {
    @Published private(set) var recordingAction: GlobalHotkeyAction?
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

    func start(for action: GlobalHotkeyAction, controller: CursorController) {
        stop(controller: controller, resumeHotkeys: false)
        recordingAction = action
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
            guard let self, self.recordingAction == action else { return event }
            let carbonMods = Self.carbonModifiers(from: event.modifierFlags)
            self.liveModifierPreview = GlobalHotkeyShortcut.modifierSymbols(for: carbonMods)
            return event
        }

        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak controller] event in
            guard let self, let controller, self.recordingAction == action else { return event }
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

            if let error = controller.updateGlobalHotkey(candidate, for: action) {
                self.feedbackMessage = error
                self.isFeedbackError = true
            } else {
                self.feedbackMessage = "已更新「\(action.displayName)」为 \(candidate.displayString)。"
                self.isFeedbackError = false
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
        recordingAction = nil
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

    private var hasCustomBindings: Bool {
        controller.preferences.emergencyRestoreHotkey != .defaultEmergencyRestore
            || controller.preferences.cycleSchemeHotkey != .defaultCycleScheme
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.md) {
            AuraSheetHeader(
                title: "自定义全局快捷键",
                subtitle: "基于原生 Carbon 全局热键与窗口内局部按键捕获，零辅助功能与输入监控权限。",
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

            VStack(spacing: AuraSpacing.sm) {
                ForEach(GlobalHotkeyAction.allCases) { action in
                    actionRow(action)
                }
            }

            Text("提示：点击快捷键胶囊后直接按下新组合键；非功能键需至少包含 ⌘、⌥ 或 ⌃ 之一，按 Esc 取消录制。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            HStack {
                Button("全部恢复默认") {
                    recorder.stop(controller: controller, resumeHotkeys: false)
                    recorder.markUnsuspendedByExternalApply()
                    if let error = controller.resetAllGlobalHotkeys() {
                        recorder.feedbackMessage = error
                        recorder.isFeedbackError = true
                    } else {
                        recorder.feedbackMessage = "已恢复全部默认全局快捷键。"
                        recorder.isFeedbackError = false
                    }
                }
                .auraGlassButtonStyle(prominent: false)
                .disabled(!hasCustomBindings && (!controller.preferences.globalHotkeysEnabled || controller.hotkeyRegistrationResult.allRegistered))

                Spacer()

                if recorder.recordingAction == nil {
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
        .frame(width: 520, height: 360)
        .auraWindowGlassBackground()
        .background(
            SheetWindowAccessor { window in
                recorder.hostWindow = window
            }
        )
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
        let isRecording = recorder.recordingAction == action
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
                    recorder.start(for: action, controller: controller)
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

    @ViewBuilder
    private func statusBadge(enabled: Bool, isRegistered: Bool) -> some View {
        if !enabled {
            Text("已暂停")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.12), in: Capsule())
        } else if isRegistered {
            Text("已生效")
                .font(.caption2)
                .foregroundStyle(AuraPalette.success)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(AuraPalette.success.opacity(0.14), in: Capsule())
        } else {
            Text("被占用")
                .font(.caption2)
                .foregroundStyle(AuraPalette.warning)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(AuraPalette.warning.opacity(0.16), in: Capsule())
        }
    }

    private func recorderLabel(isRecording: Bool, shortcut: GlobalHotkeyShortcut) -> String {
        guard isRecording else {
            return shortcut.displayString
        }
        return recorder.liveModifierPreview.isEmpty ? "请按键…" : "\(recorder.liveModifierPreview)…"
    }
}
