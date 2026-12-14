import AppKit
import SwiftUI

private enum RecorderTarget: Equatable {
    case global(GlobalHotkeyAction)
    case scheme(UUID)
}

private enum HotkeyRecorderFeedback: Equatable {
    case updatedGlobal(action: GlobalHotkeyAction, shortcutDisplay: String)
    case updatedScheme(schemeName: String?, shortcutDisplay: String)
    case clearedScheme(schemeName: String)
    case clearedAllSchemes
    case resetDefaultSingle(action: GlobalHotkeyAction)
    case resetDefaultAll(controllerNotice: String?)
    case controllerError(String)

    var isError: Bool {
        if case .controllerError = self {
            return true
        }
        return false
    }

    @MainActor
    func localizedMessage() -> String {
        switch self {
        case .updatedGlobal(let action, let shortcutDisplay):
            return AuraL10n.sheets(
                "sheets.hotkeys.feedback.updated_global",
                action.displayName,
                shortcutDisplay
            )
        case .updatedScheme(let schemeName, let shortcutDisplay):
            let resolvedName = schemeName ?? AuraL10n.sheets("sheets.hotkeys.selected_scheme_fallback")
            return AuraL10n.sheets(
                "sheets.hotkeys.feedback.updated_scheme",
                resolvedName,
                shortcutDisplay
            )
        case .clearedScheme(let schemeName):
            return AuraL10n.sheets("sheets.hotkeys.feedback.cleared_scheme", schemeName)
        case .clearedAllSchemes:
            return AuraL10n.sheets("sheets.hotkeys.feedback.cleared_all_schemes")
        case .resetDefaultSingle(let action):
            return AuraL10n.sheets(
                "sheets.hotkeys.feedback.reset_default_single",
                action.displayName,
                action.defaultShortcut.displayString
            )
        case .resetDefaultAll(let controllerNotice):
            return controllerNotice ?? AuraL10n.sheets("sheets.hotkeys.feedback.reset_default_all")
        case .controllerError(let message):
            return message
        }
    }
}

/// 管理快捷键录制态的局部事件监听器，确保 `deinit` 与显式退出双保险清理 monitor 并恢复全局热键。
@MainActor
private final class HotkeyRecorderSession: ObservableObject {
    @Published private(set) var recordingTarget: RecorderTarget?
    @Published private(set) var liveModifierPreview: String = ""
    @Published var feedback: HotkeyRecorderFeedback?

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
        feedback = nil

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
                    self.feedback = .controllerError(error)
                } else {
                    self.feedback = .updatedGlobal(action: action, shortcutDisplay: candidate.displayString)
                }
            case .scheme(let schemeID):
                let schemeName = controller.savedSchemes.first(where: { $0.id == schemeID })?.name
                if let error = controller.updateSchemeHotkey(candidate, for: schemeID) {
                    self.feedback = .controllerError(error)
                } else {
                    self.feedback = .updatedScheme(schemeName: schemeName, shortcutDisplay: candidate.displayString)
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
    @Environment(\.locale) private var locale

    private var hasCustomSystemBindings: Bool {
        controller.preferences.emergencyRestoreHotkey != .defaultEmergencyRestore
            || controller.preferences.cycleSchemeHotkey != .defaultCycleScheme
    }

    private var hasAnySchemeHotkeys: Bool {
        controller.savedSchemes.contains { $0.hotkey != nil }
    }

    var body: some View {
        let _ = locale
        VStack(alignment: .leading, spacing: AuraSpacing.md) {
            AuraSheetHeader(
                title: AuraL10n.sheets("sheets.hotkeys.title"),
                subtitle: AuraL10n.sheets("sheets.hotkeys.subtitle"),
                icon: "command.square",
                iconTint: AuraPalette.primaryAccent,
                trailing: {
                    Toggle(AuraL10n.sheets("sheets.hotkeys.toggle_enable"), isOn: Binding(
                        get: { controller.preferences.globalHotkeysEnabled },
                        set: { enabled in
                            recorder.stop(controller: controller, resumeHotkeys: false)
                            recorder.markUnsuspendedByExternalApply()
                            controller.setGlobalHotkeysEnabled(enabled)
                            recorder.feedback = nil
                        }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            )

            if let feedback = recorder.feedback {
                AuraBannerCard(
                    icon: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                    tint: feedback.isError ? AuraPalette.warning : AuraPalette.success,
                    text: feedback.localizedMessage(),
                    style: .tinted(feedback.isError ? AuraPalette.warning : AuraPalette.success)
                )
            }

            ScrollView {
                VStack(alignment: .leading, spacing: AuraSpacing.md) {
                    VStack(alignment: .leading, spacing: AuraSpacing.sm) {
                        Text(AuraL10n.sheets("sheets.hotkeys.section_system"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(GlobalHotkeyAction.allCases) { action in
                            actionRow(action)
                        }
                    }

                    VStack(alignment: .leading, spacing: AuraSpacing.sm) {
                        HStack {
                            Text(AuraL10n.sheets("sheets.hotkeys.section_schemes"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if hasAnySchemeHotkeys {
                                Button(AuraL10n.sheets("sheets.hotkeys.clear_all_schemes")) {
                                    recorder.stop(controller: controller, resumeHotkeys: true)
                                    controller.clearAllSchemeHotkeys()
                                    recorder.feedback = .clearedAllSchemes
                                }
                                .font(.caption)
                                .buttonStyle(.borderless)
                            }
                        }

                        if controller.savedSchemes.isEmpty {
                            HStack(spacing: AuraSpacing.sm) {
                                Image(systemName: "square.stack.3d.up")
                                    .foregroundStyle(.secondary)
                                Text(AuraL10n.sheets("sheets.hotkeys.empty_schemes"))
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

            Text(AuraL10n.sheets("sheets.hotkeys.hint"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button(AuraL10n.sheets("sheets.hotkeys.reset_all_button")) {
                    recorder.stop(controller: controller, resumeHotkeys: false)
                    recorder.markUnsuspendedByExternalApply()
                    if let error = controller.resetAllGlobalHotkeys() {
                        recorder.feedback = .controllerError(error)
                    } else {
                        recorder.feedback = .resetDefaultAll(controllerNotice: controller.lifecycleNotice)
                    }
                }
                .auraGlassButtonStyle(prominent: false)
                .disabled(!hasCustomSystemBindings && (!controller.preferences.globalHotkeysEnabled || controller.hotkeyRegistrationResult.allRegistered))

                Spacer()

                if recorder.recordingTarget == nil {
                    Button(AuraL10n.sheets("sheets.common.done")) {
                        recorder.stop(controller: controller, resumeHotkeys: true)
                        dismiss()
                    }
                    .auraGlassButtonStyle(prominent: true)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button(AuraL10n.sheets("sheets.common.done")) {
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
        .onChange(of: controller.resolvedLanguage) { _, _ in
            switch recorder.feedback {
            case .controllerError:
                recorder.feedback = nil
            case .resetDefaultAll:
                recorder.feedback = .resetDefaultAll(controllerNotice: nil)
            default:
                break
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
            .accessibilityLabel(
                isRecording
                    ? AuraL10n.sheets("sheets.hotkeys.a11y.recording", action.displayName)
                    : AuraL10n.sheets("sheets.hotkeys.a11y.current", action.displayName, shortcut.displayString)
            )

            Button {
                recorder.stop(controller: controller, resumeHotkeys: true)
                if let error = controller.resetGlobalHotkey(for: action) {
                    recorder.feedback = .controllerError(error)
                } else {
                    recorder.feedback = .resetDefaultSingle(action: action)
                }
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .help(AuraL10n.sheets("sheets.hotkeys.help.reset_default", action.defaultShortcut.displayString))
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
                let roleKey = scheme.roleCount == 1
                    ? "sheets.hotkeys.scheme_roles.one"
                    : "sheets.hotkeys.scheme_roles.other"
                Text(AuraL10n.sheets(roleKey, scheme.roleCount))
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
            .accessibilityLabel(schemeRecorderAccessibilityLabel(scheme: scheme, isRecording: isRecording))

            Button {
                recorder.stop(controller: controller, resumeHotkeys: true)
                if let error = controller.updateSchemeHotkey(nil, for: scheme.id) {
                    recorder.feedback = .controllerError(error)
                } else {
                    recorder.feedback = .clearedScheme(schemeName: scheme.name)
                }
            } label: {
                Image(systemName: "xmark.circle")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .help(AuraL10n.sheets("sheets.hotkeys.help.clear_scheme"))
            .disabled(scheme.hotkey == nil)
            .opacity(scheme.hotkey == nil ? 0.35 : 1.0)
        }
        .padding(AuraSpacing.md)
        .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
    }

    private func schemeRecorderAccessibilityLabel(scheme: SavedCursorScheme, isRecording: Bool) -> String {
        if isRecording {
            return AuraL10n.sheets("sheets.hotkeys.a11y.scheme_recording", scheme.name)
        }
        if let hotkey = scheme.hotkey {
            return AuraL10n.sheets("sheets.hotkeys.a11y.scheme_current", scheme.name, hotkey.displayString)
        }
        return AuraL10n.sheets("sheets.hotkeys.a11y.scheme_unbound", scheme.name)
    }

    @ViewBuilder
    private func statusBadge(enabled: Bool, isRegistered: Bool) -> some View {
        if !enabled {
            badgePill(AuraL10n.sheets("sheets.hotkeys.badge.paused"), color: .secondary, bgOpacity: 0.12)
        } else if isRegistered {
            badgePill(AuraL10n.sheets("sheets.hotkeys.badge.active"), color: AuraPalette.success, bgOpacity: 0.14)
        } else {
            badgePill(AuraL10n.sheets("sheets.hotkeys.badge.occupied"), color: AuraPalette.warning, bgOpacity: 0.16)
        }
    }

    @ViewBuilder
    private func schemeStatusBadge(enabled: Bool, hasShortcut: Bool, isRegistered: Bool) -> some View {
        if !hasShortcut {
            badgePill(AuraL10n.sheets("sheets.hotkeys.badge.unbound"), color: .secondary, bgOpacity: 0.10)
        } else if !enabled {
            badgePill(AuraL10n.sheets("sheets.hotkeys.badge.paused"), color: .secondary, bgOpacity: 0.12)
        } else if isRegistered {
            badgePill(AuraL10n.sheets("sheets.hotkeys.badge.active"), color: AuraPalette.success, bgOpacity: 0.14)
        } else {
            badgePill(AuraL10n.sheets("sheets.hotkeys.badge.occupied"), color: AuraPalette.warning, bgOpacity: 0.16)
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
            return recorder.liveModifierPreview.isEmpty
                ? AuraL10n.sheets("sheets.hotkeys.recorder.press_keys")
                : "\(recorder.liveModifierPreview)…"
        }
        return shortcut?.displayString ?? AuraL10n.sheets("sheets.hotkeys.badge.unbound")
    }
}
