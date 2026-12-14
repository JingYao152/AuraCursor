import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject private var controller = CursorController.shared
    @ObservedObject private var loginItemManager = CursorController.shared.loginItemManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.locale) private var locale

    var body: some View {
        let _ = locale
        Group {
            if !controller.appliedRolesOrdered.isEmpty {
                if controller.appliedRolesOrdered.count <= 3 {
                    ForEach(controller.appliedRolesOrdered, id: \.self) { role in
                        let name = controller.appliedDisplayName(for: role) ?? AuraL10n.shell("shell.common.customized")
                        Text(AuraL10n.shell("shell.status.role_mapping", role.shortBadgeName, name))
                    }
                } else {
                    Text(AuraL10n.shell("shell.menubar.status.customized_count", controller.appliedRolesOrdered.count))
                }
                if !controller.healthState.canApply {
                    Text(AuraL10n.shell("shell.menubar.status.engine_limited_apply_disabled"))
                }
            } else if !controller.healthState.canApply {
                Text(AuraL10n.shell("shell.menubar.status.engine_limited_default"))
            } else {
                Text(AuraL10n.shell("shell.menubar.status.default"))
            }

            if let activeScheme = controller.activeSavedScheme {
                Text(AuraL10n.shell("shell.menubar.status.active_scheme", activeScheme.name))
            }

            if controller.preferences.appearanceAutoSwitchEnabled {
                let hasBoundScheme = controller.preferences.lightSchemeID != nil || controller.preferences.darkSchemeID != nil
                Text(
                    hasBoundScheme
                        ? AuraL10n.shell("shell.menubar.status.appearance_enabled")
                        : AuraL10n.shell("shell.menubar.status.appearance_unbound")
                )
            }

            if let activeRule = controller.activeAppRule {
                Text(AuraL10n.shell("shell.menubar.status.active_app_rule", activeRule.appName, activeRule.actionSummary))
            }

            if controller.crashRecoveryNotice != nil {
                Text(AuraL10n.shell("shell.menubar.status.crash_recovered"))
            }

            Divider()

            if controller.appliedRolesOrdered.count == 1, let onlyRole = controller.appliedRolesOrdered.first {
                Button(onlyRole.restoreActionTitle) {
                    controller.restore(role: onlyRole)
                }
            } else if controller.appliedRolesOrdered.count > 1 {
                if controller.appliedRolesOrdered.count <= 3 {
                    ForEach(controller.appliedRolesOrdered, id: \.self) { role in
                        Button(role.restoreActionTitle) {
                            controller.restore(role: role)
                        }
                    }
                } else {
                    Menu(AuraL10n.shell("shell.menubar.restore_by_role", controller.appliedRolesOrdered.count)) {
                        ForEach(controller.appliedRolesOrdered, id: \.self) { role in
                            let name = controller.appliedDisplayName(for: role) ?? AuraL10n.shell("shell.common.customized")
                            Button(AuraL10n.shell("shell.menubar.restore_role_item", role.restoreActionTitle, name)) {
                                controller.restore(role: role)
                            }
                        }
                    }
                }

                Button(AuraL10n.shell("shell.menubar.restore_all")) {
                    controller.restore()
                }
            } else if controller.hasActiveAppRuleOverride && !controller.baselineEntriesByRole.isEmpty {
                Button(AuraL10n.shell("shell.menubar.cancel_auto_restore")) {
                    controller.restore()
                }
            } else {
                Button(AuraL10n.shell("shell.menubar.restore_system")) {
                    controller.restore()
                }
                .disabled(true)
            }

            Button(AuraL10n.shell("shell.menubar.open_main_window")) {
                openMainWindow()
            }

            Toggle(
                AuraL10n.shell("shell.menubar.left_handed_mode"),
                isOn: Binding(
                    get: { controller.preferences.isLeftHandedMode },
                    set: { controller.setLeftHandedMode($0) }
                )
            )

            Menu(AuraL10n.shell("shell.menubar.cursor_scale", Double(controller.currentCursorScale))) {
                ForEach(CursorScaleBounds.presets, id: \.self) { preset in
                    Button(AuraL10n.shell("shell.common.scale_multiplier", Double(preset))) {
                        controller.setCursorScale(preset)
                    }
                }
                if controller.sessionState.originalSystemCursorScale != nil {
                    Divider()
                    Button(AuraL10n.shell("shell.menu.restore_initial_scale")) {
                        controller.restoreOriginalCursorScaleIfNeeded()
                    }
                }
            }

            let enabledRulesCount = controller.appRuleConfig.rules.filter(\.isEnabled).count
            Toggle(
                enabledRulesCount == 1
                    ? AuraL10n.shell("shell.menubar.app_rules_toggle.one", enabledRulesCount)
                    : AuraL10n.shell("shell.menubar.app_rules_toggle.other", enabledRulesCount),
                isOn: Binding(
                    get: { controller.appRuleConfig.isEnabled },
                    set: { controller.setAppRulesGlobalEnabled($0) }
                )
            )

            Button(AuraL10n.shell("shell.menubar.manage_app_rules")) {
                openMainWindow()
                controller.isShowingAppRules = true
            }

            if let prevScheme = controller.previousSavedScheme {
                Button(AuraL10n.shell("shell.menubar.switch_previous_scheme", prevScheme.name)) {
                    controller.switchToPreviousSavedScheme()
                }
            }

            if !controller.savedSchemes.isEmpty {
                Menu(AuraL10n.shell("shell.menubar.switch_scheme_menu", controller.savedSchemes.count)) {
                    Picker(AuraL10n.shell("shell.menubar.switch_scheme_picker"), selection: Binding<UUID?>(
                        get: { controller.activeSavedScheme?.id },
                        set: { newID in
                            if let newID, let scheme = controller.savedSchemes.first(where: { $0.id == newID }) {
                                controller.applySavedScheme(scheme)
                            }
                        }
                    )) {
                        ForEach(controller.savedSchemes) { scheme in
                            Text(schemeMenuLabel(for: scheme)).tag(Optional(scheme.id))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Toggle(
                    AuraL10n.shell("shell.menubar.appearance_auto_switch"),
                    isOn: Binding(
                        get: { controller.preferences.appearanceAutoSwitchEnabled },
                        set: { controller.setAppearanceAutoSwitchEnabled($0) }
                    )
                )
            }

            Toggle(
                AuraL10n.shell("shell.menubar.global_hotkeys", controller.globalHotkeysSummaryLabel),
                isOn: Binding(
                    get: { controller.preferences.globalHotkeysEnabled },
                    set: { controller.setGlobalHotkeysEnabled($0) }
                )
            )

            Button(AuraL10n.shell("shell.menu.customize_hotkeys")) {
                openMainWindow()
                controller.isShowingGlobalHotkeys = true
            }

            Divider()

            Toggle(
                AuraL10n.shell("shell.menu.launch_at_login", loginItemManager.status.shortLabel),
                isOn: Binding(
                    get: { loginItemManager.status.isEnabled },
                    set: { controller.setLaunchAtLogin($0) }
                )
            )

            if case .requiresApproval = loginItemManager.status {
                Button(AuraL10n.shell("shell.menu.open_login_items_settings")) {
                    loginItemManager.openSystemSettings()
                }
            }

            Menu(AuraL10n.shell("shell.menu.language")) {
                Picker(
                    AuraL10n.shell("shell.menu.language"),
                    selection: Binding<AuraLanguage>(
                        get: { controller.preferences.appLanguage },
                        set: { controller.setAppLanguage($0) }
                    )
                ) {
                    ForEach(AuraLanguage.allCases) { language in
                        Text(language.menuDisplayName).tag(language)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Button(AuraL10n.shell("shell.menu.export_diagnostics")) {
                controller.presentDiagnosticExportPanel()
            }

            Button(AuraL10n.shell("shell.menu.check_updates", controller.currentReleaseTag)) {
                controller.openGitHubReleasesPage()
            }

            Button(AuraL10n.shell("shell.menu.reset_and_remove")) {
                openMainWindow()
                controller.requestResetConfirmation()
            }

            Divider()

            Button(AuraL10n.shell("shell.menubar.quit")) {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }

    private func schemeMenuLabel(for scheme: SavedCursorScheme) -> String {
        guard controller.preferences.globalHotkeysEnabled, let hotkey = scheme.hotkey else {
            return scheme.roleCount == 1
                ? AuraL10n.shell("shell.menubar.scheme_item.one", scheme.name, scheme.roleCount)
                : AuraL10n.shell("shell.menubar.scheme_item.other", scheme.name, scheme.roleCount)
        }
        let isConflicted = controller.hotkeyRegistrationResult.schemeRegistered[scheme.id] == false
        let hotkeyHint = isConflicted
            ? AuraL10n.shell("shell.menubar.hotkey_conflict", hotkey.displayString)
            : hotkey.displayString
        return scheme.roleCount == 1
            ? AuraL10n.shell("shell.menubar.scheme_item_hotkey.one", scheme.name, scheme.roleCount, hotkeyHint)
            : AuraL10n.shell("shell.menubar.scheme_item_hotkey.other", scheme.name, scheme.roleCount, hotkeyHint)
    }

    private func openMainWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
