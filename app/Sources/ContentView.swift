import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var controller = CursorController.shared
    @ObservedObject private var library = CursorController.shared.library
    @ObservedObject private var loginItemManager = CursorController.shared.loginItemManager
    @Environment(\.locale) private var locale
    @State private var searchText = ""
    @State private var isSavingSchemeAlert = false
    @State private var newSchemeName = ""

    var body: some View {
        let _ = locale
        ZStack {
            NavigationSplitView {
                LibrarySidebarView(
                    controller: controller,
                    library: library,
                    searchText: $searchText,
                    onChooseFile: chooseFile
                )
                .navigationSplitViewColumnWidth(min: 244, ideal: 272, max: 320)
            } detail: {
                detailWorkspace
            }
            .navigationSplitViewStyle(.balanced)

            if controller.isTargeted {
                globalDropOverlay
                    .transition(.opacity)
            }
        }
        .frame(minWidth: 780, minHeight: 540)
        .auraWindowGlassBackground()
        .onDrop(of: [UTType.fileURL], isTargeted: $controller.isTargeted) { providers in
            controller.handleDrop(providers: providers)
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                systemStatusCapsule

                Button {
                    chooseFile()
                } label: {
                    Label(AuraL10n.shell("shell.toolbar.import"), systemImage: "plus")
                }
                .help(AuraL10n.shell("shell.toolbar.import.help"))

                Button {
                    controller.isShowingAppRules = true
                } label: {
                    Label(
                        AuraL10n.shell("shell.toolbar.app_rules"),
                        systemImage: controller.hasActiveAppRuleOverride ? "bolt.badge.checkmark" : "app.badge.checkmark"
                    )
                }
                .help(AuraL10n.shell("shell.toolbar.app_rules.help"))

                schemeMenu

                if controller.hasAnyAppliedCursor {
                    Button {
                        controller.restore()
                    } label: {
                        Label(
                            controller.appliedRolesOrdered.count > 1
                                ? AuraL10n.shell("shell.action.restore_all_cursors")
                                : AuraL10n.shell("shell.action.restore_system_cursor"),
                            systemImage: "arrow.uturn.backward"
                        )
                    }
                    .help(AuraL10n.shell("shell.toolbar.restore.help"))
                }

                lifecycleMenu
            }
        }
        .sheet(isPresented: $controller.isShowingFirstLaunchDisclosure) {
            FirstLaunchDisclosureView(
                isFirstLaunch: controller.isFirstLaunchDisclosureMandatory,
                onAcknowledge: {
                    controller.acknowledgeFirstLaunchDisclosure()
                }
            )
            .interactiveDismissDisabled(controller.isFirstLaunchDisclosureMandatory)
        }
        .sheet(isPresented: $controller.isShowingAppRules) {
            AppRulesSheet()
        }
        .sheet(isPresented: $controller.isShowingGlobalHotkeys) {
            GlobalHotkeysSheet()
        }
        .sheet(isPresented: $controller.isCalibrating) {
            if let item = controller.item {
                HotspotCalibrationView(
                    cursorID: item.id,
                    asset: item.asset,
                    initialHotspot: item.hotspot,
                    isLeftHandedMode: controller.preferences.isLeftHandedMode && item.targetRole.shouldMirrorInLeftHandedMode,
                    visualEffect: item.visualEffect
                ) { hotspot in
                    controller.saveHotspot(hotspot)
                }
            }
        }
        .sheet(item: $controller.pendingSchemeSelection) { selection in
            SchemePickerSheet(
                selection: selection,
                onConfirm: { scheme in
                    controller.confirmSchemeSelection(scheme)
                },
                onCancel: {
                    controller.cancelSchemeSelection()
                }
            )
        }
        .alert(AuraL10n.shell("shell.alert.save_scheme.title"), isPresented: $isSavingSchemeAlert) {
            TextField(AuraL10n.shell("shell.alert.save_scheme.placeholder"), text: $newSchemeName)
            Button(AuraL10n.shell("shell.common.save")) {
                controller.saveCurrentAppliedAsScheme(name: newSchemeName)
            }
            Button(AuraL10n.shell("shell.common.cancel"), role: .cancel) {}
        } message: {
            Text(AuraL10n.shell("shell.alert.save_scheme.message"))
        }
        .alert(AuraL10n.shell("shell.alert.reset.title"), isPresented: $controller.isConfirmingReset) {
            Button(AuraL10n.shell("shell.alert.reset.confirm"), role: .destructive) {
                controller.resetAndRemoveAll()
            }
            Button(AuraL10n.shell("shell.common.cancel"), role: .cancel) {}
        } message: {
            Text(AuraL10n.shell("shell.alert.reset.message"))
        }
        .confirmationDialog(
            (controller.pendingPackApplyConfirmation?.validEntries.isEmpty ?? false)
                ? AuraL10n.shell("shell.dialog.uncalibrated_pack.title_all")
                : AuraL10n.shell("shell.dialog.uncalibrated_pack.title_partial"),
            isPresented: Binding(
                get: { controller.pendingPackApplyConfirmation != nil },
                set: { if !$0 { controller.pendingPackApplyConfirmation = nil } }
            ),
            presenting: controller.pendingPackApplyConfirmation
        ) { pending in
            if !pending.validEntries.isEmpty {
                Button(AuraL10n.shell("shell.dialog.uncalibrated_pack.apply_valid_only", pending.validEntries.count)) {
                    controller.executePackCoreRolesApply(includeUncalibrated: false)
                }
            }
            Button(
                AuraL10n.shell(
                    "shell.dialog.uncalibrated_pack.apply_all_centered",
                    pending.validEntries.count + pending.uncalibratedEntries.count
                )
            ) {
                controller.executePackCoreRolesApply(includeUncalibrated: true)
            }
            Button(AuraL10n.shell("shell.common.cancel"), role: .cancel) {
                controller.pendingPackApplyConfirmation = nil
            }
        } message: { pending in
            let badNames = pending.uncalibratedEntries
                .map { $0.role.shortBadgeName }
                .joined(separator: AuraL10n.shell("shell.common.list_separator"))
            Text(AuraL10n.shell("shell.dialog.uncalibrated_pack.message", pending.packName, badNames))
        }
        .animation(.easeInOut(duration: 0.16), value: controller.isTargeted)
    }

    private var schemeMenu: some View {
        Menu {
            Button(AuraL10n.shell("shell.scheme_menu.save_current")) {
                newSchemeName = controller.item?.packName ?? AuraL10n.shell("shell.scheme_menu.default_name")
                isSavingSchemeAlert = true
            }
            .disabled(!controller.hasAnyAppliedCursor)

            if !controller.savedSchemes.isEmpty {
                Divider()
                ForEach(controller.savedSchemes) { scheme in
                    let title = scheme.roleCount == 1
                        ? AuraL10n.shell("shell.scheme_menu.switch_item.one", scheme.name, scheme.roleCount)
                        : AuraL10n.shell("shell.scheme_menu.switch_item.other", scheme.name, scheme.roleCount)
                    Button(title) {
                        controller.applySavedScheme(scheme)
                    }
                }
                Divider()
                Menu(AuraL10n.shell("shell.scheme_menu.appearance_auto_switch")) {
                    Toggle(
                        AuraL10n.shell("shell.scheme_menu.follow_system_appearance"),
                        isOn: Binding(
                            get: { controller.preferences.appearanceAutoSwitchEnabled },
                            set: { controller.setAppearanceAutoSwitchEnabled($0) }
                        )
                    )
                    Divider()
                    Menu(AuraL10n.shell("shell.scheme_menu.light_scheme")) {
                        Picker(AuraL10n.shell("shell.scheme_menu.light_scheme"), selection: Binding<UUID?>(
                            get: { controller.preferences.lightSchemeID },
                            set: { controller.setLightSchemeID($0) }
                        )) {
                            Text(AuraL10n.shell("shell.scheme_menu.unbound")).tag(Optional<UUID>.none)
                            ForEach(controller.savedSchemes) { scheme in
                                Text(scheme.name).tag(Optional(scheme.id))
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                    Menu(AuraL10n.shell("shell.scheme_menu.dark_scheme")) {
                        Picker(AuraL10n.shell("shell.scheme_menu.dark_scheme"), selection: Binding<UUID?>(
                            get: { controller.preferences.darkSchemeID },
                            set: { controller.setDarkSchemeID($0) }
                        )) {
                            Text(AuraL10n.shell("shell.scheme_menu.unbound")).tag(Optional<UUID>.none)
                            ForEach(controller.savedSchemes) { scheme in
                                Text(scheme.name).tag(Optional(scheme.id))
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                }
                Divider()
                Menu(AuraL10n.shell("shell.scheme_menu.delete_saved")) {
                    ForEach(controller.savedSchemes) { scheme in
                        Button(AuraL10n.shell("shell.scheme_menu.delete_item", scheme.name), role: .destructive) {
                            controller.deleteSavedScheme(id: scheme.id)
                        }
                    }
                }
            } else {
                Divider()
                Text(AuraL10n.shell("shell.scheme_menu.empty"))
            }
        } label: {
            Label(AuraL10n.shell("shell.toolbar.schemes"), systemImage: "square.stack.3d.up")
        }
        .help(AuraL10n.shell("shell.toolbar.schemes.help"))
    }

    private var lifecycleMenu: some View {
        Menu {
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

            Button(AuraL10n.shell("shell.menu.recheck_cgs")) {
                controller.runHealthCheck()
            }

            Toggle(
                AuraL10n.shell("shell.lifecycle.left_handed_mode"),
                isOn: Binding(
                    get: { controller.preferences.isLeftHandedMode },
                    set: { controller.setLeftHandedMode($0) }
                )
            )

            Menu(AuraL10n.shell("shell.lifecycle.cursor_scale", Double(controller.currentCursorScale))) {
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

            Toggle(
                AuraL10n.shell(
                    "shell.lifecycle.global_hotkeys",
                    controller.preferences.emergencyRestoreHotkey.displayString,
                    controller.preferences.cycleSchemeHotkey.displayString
                ),
                isOn: Binding(
                    get: { controller.preferences.globalHotkeysEnabled },
                    set: { controller.setGlobalHotkeysEnabled($0) }
                )
            )

            Button(AuraL10n.shell("shell.menu.customize_hotkeys")) {
                controller.isShowingGlobalHotkeys = true
            }

            Toggle(
                AuraL10n.shell("shell.lifecycle.auto_apply_on_drop"),
                isOn: Binding(
                    get: { controller.preferences.autoApplyOnDrop },
                    set: { controller.setAutoApplyOnDrop($0) }
                )
            )

            Toggle(
                AuraL10n.shell("shell.lifecycle.group_by_pack"),
                isOn: Binding(
                    get: { controller.preferences.libraryViewMode == .groupedByPack },
                    set: { controller.setLibraryViewMode($0 ? .groupedByPack : .flat) }
                )
            )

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

            Divider()

            Menu(AuraL10n.shell("shell.lifecycle.load_builtin_packs")) {
                Button(AuraL10n.shell("shell.lifecycle.load_all_builtin_packs")) {
                    controller.importAllBuiltinStarterPacks()
                }
                Divider()
                ForEach(BuiltinStarterPacks.all) { pack in
                    let title = pack.cursors.count == 1
                        ? AuraL10n.shell("shell.lifecycle.builtin_pack_item.one", pack.name, pack.cursors.count)
                        : AuraL10n.shell("shell.lifecycle.builtin_pack_item.other", pack.name, pack.cursors.count)
                    Button(title) {
                        controller.importBuiltinStarterPack(pack)
                    }
                }
            }

            Button(AuraL10n.shell("shell.lifecycle.export_applied_cape")) {
                controller.presentExportCapePanelForAppliedRoles()
            }
            .disabled(!controller.hasAnyAppliedCursor)

            Button(AuraL10n.shell("shell.menu.export_diagnostics")) {
                controller.presentDiagnosticExportPanel()
            }

            Button(AuraL10n.shell("shell.lifecycle.usage_and_safety")) {
                controller.openFirstLaunchDisclosure()
            }

            Button(AuraL10n.shell("shell.menu.check_updates", controller.currentReleaseTag)) {
                controller.openGitHubReleasesPage()
            }

            Divider()

            Button(AuraL10n.shell("shell.menu.reset_and_remove"), role: .destructive) {
                controller.requestResetConfirmation()
            }
        } label: {
            Label(AuraL10n.shell("shell.toolbar.lifecycle"), systemImage: "shield.lefthalf.filled")
        }
        .help(AuraL10n.shell("shell.toolbar.lifecycle.help"))
    }

    private var detailWorkspace: some View {
        VStack(spacing: AuraSpacing.sm) {
            FeedbackBannersStack(
                controller: controller,
                loginItemManager: loginItemManager
            )

            if let item = controller.item {
                CursorPlaygroundView(
                    item: item,
                    isApplied: controller.isCurrentItemApplied,
                    isMirrored: controller.preferences.isLeftHandedMode && item.targetRole.shouldMirrorInLeftHandedMode,
                    onCalibrate: { controller.isCalibrating = true }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                CursorInspectorBar(controller: controller, item: item)
            } else {
                emptyStageDropZone
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(AuraSpacing.md)
    }

    private var emptyStageDropZone: some View {
        VStack(spacing: AuraSpacing.lg) {
            ZStack {
                Circle()
                    .fill(AuraPalette.primaryAccent.opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: "cursorarrow.rays")
                    .font(.system(size: 32))
                    .foregroundStyle(AuraPalette.primaryAccent)
            }

            VStack(spacing: AuraSpacing.xs + 2) {
                Text(AuraL10n.shell("shell.empty_stage.title"))
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text(AuraL10n.shell("shell.empty_stage.subtitle"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: AuraSpacing.md) {
                    emptyStageActionButtons
                }
                VStack(spacing: AuraSpacing.sm) {
                    emptyStageActionButtons
                }
            }

            Text(AuraL10n.shell("shell.empty_stage.supported_formats"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(AuraSpacing.xxl + AuraSpacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .auraGlassCard(cornerRadius: AuraRadius.lg, style: .subtle)
        .overlay(
            RoundedRectangle(cornerRadius: AuraRadius.lg, style: .continuous)
                .strokeBorder(
                    AuraPalette.neutral.opacity(0.35),
                    style: StrokeStyle(lineWidth: 1.5, dash: [8, 6])
                )
        )
    }

    private var systemStatusCapsule: some View {
        let appliedRoles = controller.appliedRolesOrdered
        let dotColor: Color
        let style: GlassSurfaceStyle
        let tooltip: String

        if !controller.healthState.canApply {
            dotColor = AuraPalette.danger
            style = .tinted(AuraPalette.danger)
            tooltip = controller.healthState.noticeText ?? AuraL10n.shell("shell.status.engine_unavailable")
        } else if let activeRule = controller.activeAppRule {
            dotColor = AuraPalette.warning
            style = .tinted(AuraPalette.warning)
            tooltip = AuraL10n.shell("shell.status.app_rule_tooltip", activeRule.appName, activeRule.actionSummary)
        } else if !appliedRoles.isEmpty {
            dotColor = AuraPalette.success
            style = .tinted(AuraPalette.success)
            tooltip = appliedRoles.map { role in
                let name = controller.appliedDisplayName(for: role) ?? AuraL10n.shell("shell.common.customized")
                return AuraL10n.shell("shell.status.role_mapping", role.shortBadgeName, name)
            }.joined(separator: "\n")
        } else if case .readyWithNotice = controller.healthState {
            dotColor = AuraPalette.warning
            style = .tinted(AuraPalette.warning)
            tooltip = controller.healthState.noticeText ?? AuraL10n.shell("shell.status.untested_env_tooltip")
        } else {
            dotColor = AuraPalette.neutral.opacity(0.5)
            style = .subtle
            tooltip = AuraL10n.shell("shell.status.all_default_tooltip")
        }

        return HStack(spacing: AuraSpacing.xs + 2) {
            AuraStatusDot(color: dotColor, size: 7)

            if !controller.healthState.canApply {
                Text(AuraL10n.shell("shell.status.capsule.engine_limited"))
                    .lineLimit(1)
            } else if let activeRule = controller.activeAppRule {
                Text(AuraL10n.shell("shell.status.capsule.rule_active", activeRule.appName))
                    .lineLimit(1)
            } else if !appliedRoles.isEmpty {
                if appliedRoles.count <= 3 {
                    HStack(spacing: AuraSpacing.xs) {
                        Text(AuraL10n.shell("shell.status.capsule.applied_prefix"))
                            .foregroundStyle(.secondary)
                        ForEach(Array(appliedRoles.enumerated()), id: \.element) { idx, role in
                            if idx > 0 {
                                Text("·")
                                    .foregroundStyle(.tertiary)
                                    .accessibilityHidden(true)
                            }
                            Text(role.shortBadgeName)
                                .fontWeight(.medium)
                        }
                    }
                    .lineLimit(1)
                } else {
                    Text(AuraL10n.shell("shell.status.capsule.applied_count", appliedRoles.count))
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
            } else if case .readyWithNotice = controller.healthState {
                Text(AuraL10n.shell("shell.status.capsule.default_untested"))
                    .lineLimit(1)
            } else {
                Text(AuraL10n.shell("shell.status.capsule.default"))
                    .lineLimit(1)
            }
        }
        .font(.caption)
        .padding(.horizontal, AuraSpacing.sm + 2)
        .padding(.vertical, AuraSpacing.xs)
        .auraGlassSurface(style: style, in: Capsule())
        .help(tooltip)
    }

    @ViewBuilder
    private var emptyStageActionButtons: some View {
        Button(AuraL10n.shell("shell.empty_stage.choose_files")) {
            chooseFile()
        }
        .fixedSize(horizontal: true, vertical: false)
        .auraGlassButtonStyle(prominent: true)
        .controlSize(.large)

        Button(AuraL10n.shell("shell.empty_stage.load_builtin")) {
            controller.importAllBuiltinStarterPacks()
        }
        .fixedSize(horizontal: true, vertical: false)
        .auraGlassButtonStyle(prominent: false)
        .controlSize(.large)
    }

    private var globalDropOverlay: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
            VStack(spacing: AuraSpacing.md) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(AuraPalette.primaryAccent)
                Text(AuraL10n.shell("shell.drop_overlay.title"))
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                Text(AuraL10n.shell("shell.drop_overlay.subtitle"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(AuraSpacing.xxl)
            .auraGlassCard(cornerRadius: AuraRadius.lg, style: .prominent)
            .overlay(
                RoundedRectangle(cornerRadius: AuraRadius.lg, style: .continuous)
                    .strokeBorder(AuraPalette.primaryAccent, lineWidth: 2)
            )
        }
        .allowsHitTesting(false)
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            UTType(filenameExtension: "cur") ?? .data,
            UTType(filenameExtension: "ani") ?? .data,
            .svg,
            .png,
            .gif,
            UTType(filenameExtension: "cape") ?? .propertyList,
            .folder,
            .zip
        ]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        if panel.runModal() == .OK {
            controller.importFiles(panel.urls)
        }
    }
}
