import AppKit
import SwiftUI

struct GlobalHotkeysSheet: View {
    @ObservedObject private var controller = CursorController.shared
    @Environment(\.dismiss) private var dismiss

    @State private var recordingAction: GlobalHotkeyAction?
    @State private var liveModifierPreview: String = ""
    @State private var feedbackMessage: String?
    @State private var isFeedbackError: Bool = false
    @State private var keyDownMonitor: Any?
    @State private var flagsMonitor: Any?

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
                            stopRecording()
                            controller.setGlobalHotkeysEnabled(enabled)
                            feedbackMessage = nil
                        }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            )

            if let feedbackMessage {
                AuraBannerCard(
                    icon: isFeedbackError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                    tint: isFeedbackError ? AuraPalette.warning : AuraPalette.success,
                    text: feedbackMessage,
                    style: .tinted(isFeedbackError ? AuraPalette.warning : AuraPalette.success)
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
                    stopRecording()
                    if let error = controller.resetAllGlobalHotkeys() {
                        feedbackMessage = error
                        isFeedbackError = true
                    } else {
                        feedbackMessage = "已恢复全部默认全局快捷键。"
                        isFeedbackError = false
                    }
                }
                .auraGlassButtonStyle(prominent: false)
                .disabled(!hasCustomBindings)

                Spacer()

                if recordingAction == nil {
                    Button("完成") {
                        stopRecording()
                        dismiss()
                    }
                    .auraGlassButtonStyle(prominent: true)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("完成") {
                        stopRecording()
                        dismiss()
                    }
                    .auraGlassButtonStyle(prominent: true)
                }
            }
        }
        .padding(AuraSpacing.lg + 2)
        .frame(width: 520, height: 360)
        .auraWindowGlassBackground()
        .onDisappear {
            stopRecording()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stopRecording()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            stopRecording()
        }
    }

    private func actionRow(_ action: GlobalHotkeyAction) -> some View {
        let shortcut = controller.hotkeyShortcut(for: action)
        let isRecording = recordingAction == action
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
                    stopRecording()
                } else {
                    startRecording(for: action)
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
                stopRecording()
                if let error = controller.resetGlobalHotkey(for: action) {
                    feedbackMessage = error
                    isFeedbackError = true
                } else {
                    feedbackMessage = "已恢复「\(action.displayName)」为默认 \(action.defaultShortcut.displayString)。"
                    isFeedbackError = false
                }
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .help("恢复默认（\(action.defaultShortcut.displayString)）")
            .disabled(isDefault)
            .opacity(isDefault ? 0.35 : 1.0)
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
        return liveModifierPreview.isEmpty ? "请按键…" : "\(liveModifierPreview)…"
    }

    private func startRecording(for action: GlobalHotkeyAction) {
        stopRecording()
        recordingAction = action
        liveModifierPreview = ""
        feedbackMessage = nil
        isFeedbackError = false
        controller.setGlobalHotkeysSuspended(true)

        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            guard recordingAction == action else { return event }
            let carbonMods = Self.carbonModifiers(from: event.modifierFlags)
            liveModifierPreview = GlobalHotkeyShortcut.modifierSymbols(for: carbonMods)
            return event
        }

        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard recordingAction == action else { return event }
            if event.isARepeat {
                return nil
            }
            let keyCode = UInt32(event.keyCode)
            if keyCode == GlobalHotkeyShortcut.escapeKeyCode {
                stopRecording()
                return nil
            }
            let carbonMods = Self.carbonModifiers(from: event.modifierFlags)
            let candidate = GlobalHotkeyShortcut(keyCode: keyCode, carbonModifiers: carbonMods)
            stopRecording()

            if let error = controller.updateGlobalHotkey(candidate, for: action) {
                feedbackMessage = error
                isFeedbackError = true
            } else {
                feedbackMessage = "已更新「\(action.displayName)」为 \(candidate.displayString)。"
                isFeedbackError = false
            }
            return nil
        }
    }

    private func stopRecording() {
        if let keyDownMonitor {
            NSEvent.removeMonitor(keyDownMonitor)
            self.keyDownMonitor = nil
        }
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
            self.flagsMonitor = nil
        }
        if recordingAction != nil {
            recordingAction = nil
            liveModifierPreview = ""
            controller.setGlobalHotkeysSuspended(false)
        }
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
