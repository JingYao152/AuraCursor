import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject private var controller = CursorController.shared
    @ObservedObject private var loginItemManager = CursorController.shared.loginItemManager
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if !controller.appliedRolesOrdered.isEmpty {
                if controller.appliedRolesOrdered.count <= 3 {
                    ForEach(controller.appliedRolesOrdered, id: \.self) { role in
                        let name = controller.appliedDisplayName(for: role) ?? "已自定义"
                        Text("\(role.shortBadgeName)：\(name)")
                    }
                } else {
                    Text("已自定义 \(controller.appliedRolesOrdered.count) 个系统光标角色")
                }
                if !controller.healthState.canApply {
                    Text("引擎受限：新应用已禁用")
                }
            } else if !controller.healthState.canApply {
                Text("引擎受限：系统光标保持默认")
            } else {
                Text("系统光标：默认")
            }

            if let activeScheme = controller.activeSavedScheme {
                Text("当前方案：\(activeScheme.name)")
            }

            if controller.preferences.appearanceAutoSwitchEnabled {
                let hasBoundScheme = controller.preferences.lightSchemeID != nil || controller.preferences.darkSchemeID != nil
                Text(hasBoundScheme ? "外观联动：浅/深色自动切换已开启" : "外观联动：已开启（待绑定浅/深色方案）")
            }

            if let activeRule = controller.activeAppRule {
                Text("按应用规则生效：\(activeRule.appName)（\(activeRule.actionSummary)）")
            }

            if controller.crashRecoveryNotice != nil {
                Text("上次异常退出，已恢复系统光标")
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
                    Menu("按角色恢复（\(controller.appliedRolesOrdered.count)）") {
                        ForEach(controller.appliedRolesOrdered, id: \.self) { role in
                            let name = controller.appliedDisplayName(for: role) ?? "已自定义"
                            Button("\(role.restoreActionTitle)（\(name)）") {
                                controller.restore(role: role)
                            }
                        }
                    }
                }

                Button("恢复全部系统光标") {
                    controller.restore()
                }
            } else if controller.hasActiveAppRuleOverride && !controller.baselineEntriesByRole.isEmpty {
                Button("取消离开后自动恢复") {
                    controller.restore()
                }
            } else {
                Button("恢复系统光标") {
                    controller.restore()
                }
                .disabled(true)
            }

            Button("打开 AuraCursor 主窗口") {
                openMainWindow()
            }

            Toggle(
                "左撇子镜像模式",
                isOn: Binding(
                    get: { controller.preferences.isLeftHandedMode },
                    set: { controller.setLeftHandedMode($0) }
                )
            )

            Menu(String(format: "光标缩放（%.2f×）", controller.currentCursorScale)) {
                ForEach(CursorScaleBounds.presets, id: \.self) { preset in
                    Button(String(format: "%.1f×", preset)) {
                        controller.setCursorScale(preset)
                    }
                }
                if controller.sessionState.originalSystemCursorScale != nil {
                    Divider()
                    Button("还原初始系统缩放") {
                        controller.restoreOriginalCursorScaleIfNeeded()
                    }
                }
            }

            Toggle(
                "按前台应用自动规则（\(controller.appRuleConfig.rules.filter(\.isEnabled).count) 条）",
                isOn: Binding(
                    get: { controller.appRuleConfig.isEnabled },
                    set: { controller.setAppRulesGlobalEnabled($0) }
                )
            )

            Button("管理按应用规则…") {
                openMainWindow()
                controller.isShowingAppRules = true
            }

            if let prevScheme = controller.previousSavedScheme {
                Button("切回上一套方案：\(prevScheme.name)") {
                    controller.switchToPreviousSavedScheme()
                }
            }

            if !controller.savedSchemes.isEmpty {
                Menu("切换已保存方案（\(controller.savedSchemes.count)）") {
                    Picker("切换已保存方案", selection: Binding<UUID?>(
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
                    "跟随系统浅/深色自动切换",
                    isOn: Binding(
                        get: { controller.preferences.appearanceAutoSwitchEnabled },
                        set: { controller.setAppearanceAutoSwitchEnabled($0) }
                    )
                )
            }

            Toggle(
                "全局热键（\(controller.globalHotkeysSummaryLabel)）",
                isOn: Binding(
                    get: { controller.preferences.globalHotkeysEnabled },
                    set: { controller.setGlobalHotkeysEnabled($0) }
                )
            )

            Button("自定义全局热键…") {
                openMainWindow()
                controller.isShowingGlobalHotkeys = true
            }

            Divider()

            Toggle(
                "登录时自动启动（\(loginItemManager.status.shortLabel)）",
                isOn: Binding(
                    get: { loginItemManager.status.isEnabled },
                    set: { controller.setLaunchAtLogin($0) }
                )
            )

            if case .requiresApproval = loginItemManager.status {
                Button("在系统设置中允许登录项…") {
                    loginItemManager.openSystemSettings()
                }
            }

            Button("导出诊断包…") {
                controller.presentDiagnosticExportPanel()
            }

            Button("恢复并移除…") {
                openMainWindow()
                controller.requestResetConfirmation()
            }

            Divider()

            Button("退出 AuraCursor") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }

    private func schemeMenuLabel(for scheme: SavedCursorScheme) -> String {
        guard controller.preferences.globalHotkeysEnabled, let hotkey = scheme.hotkey else {
            return "\(scheme.name)（\(scheme.roleCount) 角色）"
        }
        let isConflicted = controller.hotkeyRegistrationResult.schemeRegistered[scheme.id] == false
        let hotkeyHint = isConflicted ? "\(hotkey.displayString) 热键冲突" : hotkey.displayString
        return "\(scheme.name)（\(scheme.roleCount) 角色 · \(hotkeyHint)）"
    }

    private func openMainWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
