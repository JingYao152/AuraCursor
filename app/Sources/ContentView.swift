import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var controller = CursorController.shared
    @ObservedObject private var library = CursorController.shared.library
    @ObservedObject private var loginItemManager = CursorController.shared.loginItemManager
    @State private var searchText = ""
    @State private var isSavingSchemeAlert = false
    @State private var newSchemeName = ""

    var body: some View {
        ZStack {
            NavigationSplitView {
                LibrarySidebarView(
                    controller: controller,
                    library: library,
                    searchText: $searchText,
                    onChooseFile: chooseFile
                )
                .navigationSplitViewColumnWidth(min: 236, ideal: 265, max: 320)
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
                    Label("导入光标", systemImage: "plus")
                }
                .help("选择 .cur / .ani / .svg / .png / .gif / .cape、指针包文件夹或 .zip 导入")

                Button {
                    controller.isShowingAppRules = true
                } label: {
                    Label("按应用规则", systemImage: controller.hasActiveAppRuleOverride ? "bolt.badge.checkmark" : "app.badge.checkmark")
                }
                .help("配置切入远程桌面、虚拟机或设计软件时的自动回退与切换规则")

                schemeMenu

                if controller.hasAnyAppliedCursor {
                    Button {
                        controller.restore()
                    } label: {
                        Label(controller.appliedRolesOrdered.count > 1 ? "恢复全部光标" : "恢复系统光标", systemImage: "arrow.uturn.backward")
                    }
                    .help("恢复全部已修改的系统默认光标")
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
        .alert("保存当前光标方案", isPresented: $isSavingSchemeAlert) {
            TextField("方案名称", text: $newSchemeName)
            Button("保存") {
                controller.saveCurrentAppliedAsScheme(name: newSchemeName)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将当前已应用的系统光标角色组合保存为可一键切换的命名方案。")
        }
        .alert("确认恢复并移除？", isPresented: $controller.isConfirmingReset) {
            Button("恢复并移除", role: .destructive) {
                controller.resetAndRemoveAll()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将立即恢复全部系统默认光标、注销登录自启项并清除本地应用会话状态。重启后不再自动应用自定义光标，你的光标库条目与原始指针文件不会被删除。")
        }
        .confirmationDialog(
            (controller.pendingPackApplyConfirmation?.validEntries.isEmpty ?? false)
                ? "角色热点越界未校准"
                : "部分角色热点越界未校准",
            isPresented: Binding(
                get: { controller.pendingPackApplyConfirmation != nil },
                set: { if !$0 { controller.pendingPackApplyConfirmation = nil } }
            ),
            presenting: controller.pendingPackApplyConfirmation
        ) { pending in
            if !pending.validEntries.isEmpty {
                Button("仅应用有效角色（跳过越界项，共 \(pending.validEntries.count) 个）") {
                    controller.executePackCoreRolesApply(includeUncalibrated: false)
                }
            }
            Button("使用中心热点一并应用（共 \(pending.validEntries.count + pending.uncalibratedEntries.count) 个）") {
                controller.executePackCoreRolesApply(includeUncalibrated: true)
            }
            Button("取消", role: .cancel) {
                controller.pendingPackApplyConfirmation = nil
            }
        } message: { pending in
            let badNames = pending.uncalibratedEntries.map { $0.role.shortBadgeName }.joined(separator: "、")
            Text("“\(pending.packName)”中的 \(badNames) 原始热点越界且尚未校准，请选择处理方式：")
        }
        .animation(.easeInOut(duration: 0.16), value: controller.isTargeted)
    }

    private var schemeMenu: some View {
        Menu {
            Button("将当前已应用光标保存为方案…") {
                newSchemeName = controller.item?.packName ?? "我的光标方案"
                isSavingSchemeAlert = true
            }
            .disabled(!controller.hasAnyAppliedCursor)

            if !controller.savedSchemes.isEmpty {
                Divider()
                ForEach(controller.savedSchemes) { scheme in
                    Button("切换：\(scheme.name)（\(scheme.roleCount) 角色）") {
                        controller.applySavedScheme(scheme)
                    }
                }
                Divider()
                Menu("浅/深色外观自动切换") {
                    Toggle(
                        "跟随系统外观自动切换",
                        isOn: Binding(
                            get: { controller.preferences.appearanceAutoSwitchEnabled },
                            set: { controller.setAppearanceAutoSwitchEnabled($0) }
                        )
                    )
                    Divider()
                    Menu("浅色模式方案") {
                        Picker("浅色模式方案", selection: Binding<UUID?>(
                            get: { controller.preferences.lightSchemeID },
                            set: { controller.setLightSchemeID($0) }
                        )) {
                            Text("未绑定").tag(Optional<UUID>.none)
                            ForEach(controller.savedSchemes) { scheme in
                                Text(scheme.name).tag(Optional(scheme.id))
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                    Menu("深色模式方案") {
                        Picker("深色模式方案", selection: Binding<UUID?>(
                            get: { controller.preferences.darkSchemeID },
                            set: { controller.setDarkSchemeID($0) }
                        )) {
                            Text("未绑定").tag(Optional<UUID>.none)
                            ForEach(controller.savedSchemes) { scheme in
                                Text(scheme.name).tag(Optional(scheme.id))
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                }
                Divider()
                Menu("删除已保存方案") {
                    ForEach(controller.savedSchemes) { scheme in
                        Button("删除“\(scheme.name)”", role: .destructive) {
                            controller.deleteSavedScheme(id: scheme.id)
                        }
                    }
                }
            } else {
                Divider()
                Text("暂无已保存方案")
            }
        } label: {
            Label("方案", systemImage: "square.stack.3d.up")
        }
        .help("保存当前混搭或整包方案，并在多套方案间一键切换")
    }

    private var lifecycleMenu: some View {
        Menu {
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

            Button("重新检测 CGS 引擎") {
                controller.runHealthCheck()
            }

            Toggle(
                "左撇子镜像模式（水平翻转方向性光标）",
                isOn: Binding(
                    get: { controller.preferences.isLeftHandedMode },
                    set: { controller.setLeftHandedMode($0) }
                )
            )

            Menu(String(format: "系统光标缩放（%.2f×）", controller.currentCursorScale)) {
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
                "全局热键（\(controller.preferences.emergencyRestoreHotkey.displayString) 恢复 / \(controller.preferences.cycleSchemeHotkey.displayString) 切方案）",
                isOn: Binding(
                    get: { controller.preferences.globalHotkeysEnabled },
                    set: { controller.setGlobalHotkeysEnabled($0) }
                )
            )

            Button("自定义全局热键…") {
                controller.isShowingGlobalHotkeys = true
            }

            Toggle(
                "拖入后自动应用有效光标",
                isOn: Binding(
                    get: { controller.preferences.autoApplyOnDrop },
                    set: { controller.setAutoApplyOnDrop($0) }
                )
            )

            Toggle(
                "侧边栏按指针包分组",
                isOn: Binding(
                    get: { controller.preferences.libraryViewMode == .groupedByPack },
                    set: { controller.setLibraryViewMode($0 ? .groupedByPack : .flat) }
                )
            )

            Divider()

            Menu("载入内置矢量套装") {
                Button("载入全部内置套装（浅色 + 深色）") {
                    controller.importAllBuiltinStarterPacks()
                }
                Divider()
                ForEach(BuiltinStarterPacks.all) { pack in
                    Button("\(pack.name)（\(pack.cursors.count) 角色）") {
                        controller.importBuiltinStarterPack(pack)
                    }
                }
            }

            Button("导出当前已应用方案为 .cape…") {
                controller.presentExportCapePanelForAppliedRoles()
            }
            .disabled(!controller.hasAnyAppliedCursor)

            Button("导出诊断包…") {
                controller.presentDiagnosticExportPanel()
            }

            Button("使用与安全说明…") {
                controller.openFirstLaunchDisclosure()
            }

            Divider()

            Button("恢复并移除…", role: .destructive) {
                controller.requestResetConfirmation()
            }
        } label: {
            Label("生命周期与安全", systemImage: "shield.lefthalf.filled")
        }
        .help("管理登录自启、引擎状态与恢复重置")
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
                Text("拖入 .cur / .ani / .svg / .png / .gif / .cape、指针包文件夹或 .zip 压缩包")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text("导入后可在 Live Cursor Playground 中安全试玩，矢量光标自动按 1x/2x/3x 高清渲染，校准热点后即可应用到系统光标（支持箭头、文本、手型、等待、调整等 13 个角色）。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            HStack(spacing: AuraSpacing.md) {
                Button("选择光标文件、文件夹或 ZIP…") {
                    chooseFile()
                }
                .auraGlassButtonStyle(prominent: true)
                .controlSize(.large)

                Button("载入内置浅/深色矢量套装") {
                    controller.importAllBuiltinStarterPacks()
                }
                .auraGlassButtonStyle(prominent: false)
                .controlSize(.large)
            }

            Text("支持单个/多个 .cur、.ani、.svg、.png、.gif、.cape、Xcursor / Install.inf 文件夹及 .zip 压缩包")
                .font(.caption)
                .foregroundStyle(.secondary)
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
            tooltip = controller.healthState.noticeText ?? "CGS 引擎不可用"
        } else if let activeRule = controller.activeAppRule {
            dotColor = AuraPalette.warning
            style = .tinted(AuraPalette.warning)
            tooltip = "已触发按应用规则：\(activeRule.appName)（\(activeRule.actionSummary)）"
        } else if !appliedRoles.isEmpty {
            dotColor = AuraPalette.success
            style = .tinted(AuraPalette.success)
            tooltip = appliedRoles.map { role in
                "\(role.shortBadgeName)：\(controller.appliedDisplayName(for: role) ?? "已自定义")"
            }.joined(separator: "\n")
        } else if case .readyWithNotice = controller.healthState {
            dotColor = AuraPalette.warning
            style = .tinted(AuraPalette.warning)
            tooltip = controller.healthState.noticeText ?? "当前环境未测试"
        } else {
            dotColor = AuraPalette.neutral.opacity(0.5)
            style = .subtle
            tooltip = "全部系统光标保持默认"
        }

        return HStack(spacing: AuraSpacing.xs + 2) {
            AuraStatusDot(color: dotColor, size: 7)

            if !controller.healthState.canApply {
                Text("引擎受限：默认光标")
                    .lineLimit(1)
            } else if let activeRule = controller.activeAppRule {
                Text("规则生效：\(activeRule.appName)")
                    .lineLimit(1)
            } else if !appliedRoles.isEmpty {
                if appliedRoles.count <= 3 {
                    HStack(spacing: AuraSpacing.xs) {
                        Text("已应用")
                            .foregroundStyle(.secondary)
                        ForEach(Array(appliedRoles.enumerated()), id: \.element) { idx, role in
                            if idx > 0 {
                                Text("·")
                                    .foregroundStyle(.tertiary)
                            }
                            Text(role.shortBadgeName)
                                .fontWeight(.medium)
                        }
                    }
                    .lineLimit(1)
                } else {
                    Text("已应用 \(appliedRoles.count) 个角色")
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
            } else if case .readyWithNotice = controller.healthState {
                Text("系统光标：默认（未测试环境）")
                    .lineLimit(1)
            } else {
                Text("系统光标：默认")
                    .lineLimit(1)
            }
        }
        .font(.caption)
        .padding(.horizontal, AuraSpacing.sm + 2)
        .padding(.vertical, AuraSpacing.xs)
        .auraGlassSurface(style: style, in: Capsule())
        .help(tooltip)
    }

    private var globalDropOverlay: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
            VStack(spacing: AuraSpacing.md) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(AuraPalette.primaryAccent)
                Text("松开以导入 .cur / .ani / .svg / .png / .gif / .cape、文件夹或 .zip")
                    .font(.title3.bold())
                Text("不会打断当前预览或已应用的系统光标")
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
