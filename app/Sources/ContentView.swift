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

    private struct LibraryPackGroup: Identifiable {
        let id: String
        let packID: UUID?
        let title: String
        let entries: [LibraryEntry]
    }

    private var filteredEntries: [LibraryEntry] {
        let ordered = Array(library.entries.reversed())
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return ordered.filter { entry in
            let matchesFilter: Bool
            switch controller.preferences.libraryFilter {
            case .all:
                matchesFilter = true
            case .applicable:
                matchesFilter = entry.isApplicableInMVP
            case .needsCalibration:
                let summary = controller.summary(for: entry)
                matchesFilter = (summary?.needsCalibration == true && entry.hotspotX == nil)
            }
            guard matchesFilter else { return false }
            guard !query.isEmpty else { return true }
            return entry.fileName.localizedCaseInsensitiveContains(query)
                || (entry.packName?.localizedCaseInsensitiveContains(query) ?? false)
                || (entry.schemeName?.localizedCaseInsensitiveContains(query) ?? false)
                || (entry.role?.displayName.localizedCaseInsensitiveContains(query) ?? false)
                || (entry.role?.shortBadgeName.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private var groupedEntries: [LibraryPackGroup] {
        var order: [String] = []
        var buckets: [String: (packID: UUID?, title: String, entries: [LibraryEntry])] = [:]
        for entry in filteredEntries {
            let key = entry.packID?.uuidString ?? "standalone"
            if buckets[key] == nil {
                order.append(key)
                let title: String
                if let packName = entry.packName {
                    title = entry.schemeName.map { "\(packName) · \($0)" } ?? packName
                } else {
                    title = "独立光标"
                }
                buckets[key] = (entry.packID, title, [])
            }
            buckets[key]?.entries.append(entry)
        }
        return order.compactMap { key in
            guard let bucket = buckets[key] else { return nil }
            return LibraryPackGroup(id: key, packID: bucket.packID, title: bucket.title, entries: bucket.entries)
        }
    }

    var body: some View {
        ZStack {
            NavigationSplitView {
                sidebar
                    .navigationSplitViewColumnWidth(min: 225, ideal: 265, max: 320)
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
                .help("选择 .cur / .ani / .svg、含 Install.inf 的文件夹或 .zip 指针包导入")

                Button {
                    controller.isShowingAppRules = true
                } label: {
                    Label("按应用规则", systemImage: controller.hasActiveAppRuleOverride ? "bolt.badge.checkmark" : "app.badge.checkmark")
                }
                .help("配置切入远程桌面、虚拟机或设计软件时的自动回退与切换规则")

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
                                Button(controller.preferences.lightSchemeID == nil ? "✓ 未绑定" : "未绑定") {
                                    controller.setLightSchemeID(nil)
                                }
                                ForEach(controller.savedSchemes) { scheme in
                                    let selected = controller.preferences.lightSchemeID == scheme.id
                                    Button(selected ? "✓ \(scheme.name)" : scheme.name) {
                                        controller.setLightSchemeID(scheme.id)
                                    }
                                }
                            }
                            Menu("深色模式方案") {
                                Button(controller.preferences.darkSchemeID == nil ? "✓ 未绑定" : "未绑定") {
                                    controller.setDarkSchemeID(nil)
                                }
                                ForEach(controller.savedSchemes) { scheme in
                                    let selected = controller.preferences.darkSchemeID == scheme.id
                                    Button(selected ? "✓ \(scheme.name)" : scheme.name) {
                                        controller.setDarkSchemeID(scheme.id)
                                    }
                                }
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

                if controller.hasAnyAppliedCursor {
                    Button {
                        controller.restore()
                    } label: {
                        Label(controller.appliedRolesOrdered.count > 1 ? "恢复全部光标" : "恢复系统光标", systemImage: "arrow.uturn.backward")
                    }
                    .help("恢复全部已修改的系统默认光标")
                }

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
        .sheet(isPresented: $controller.isCalibrating) {
            if let item = controller.item {
                HotspotCalibrationView(
                    cursorID: item.id,
                    asset: item.asset,
                    initialHotspot: item.hotspot,
                    isLeftHandedMode: controller.preferences.isLeftHandedMode && item.targetRole.shouldMirrorInLeftHandedMode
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

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.callout)
                TextField("搜索名称、包名或角色…", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.callout)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .auraGlassCard(cornerRadius: 10, style: .subtle)
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 6)

            if !library.entries.isEmpty {
                HStack(spacing: 6) {
                    Picker("筛选", selection: Binding(
                        get: { controller.preferences.libraryFilter },
                        set: { controller.setLibraryFilter($0) }
                    )) {
                        ForEach(LibraryFilterMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)

                    Button {
                        let next: LibraryViewMode = controller.preferences.libraryViewMode == .groupedByPack ? .flat : .groupedByPack
                        controller.setLibraryViewMode(next)
                    } label: {
                        Image(systemName: controller.preferences.libraryViewMode == .groupedByPack ? "folder.fill" : "list.bullet")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .help(controller.preferences.libraryViewMode == .groupedByPack ? "当前：按指针包分组（点击切为平铺）" : "当前：全部列表（点击切为按包分组）")
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }

            if library.entries.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "cursorarrow.rays")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text("光标库为空")
                        .font(.headline)
                    Text("拖入 .cur / .ani / .svg、指针包文件夹或 .zip 即可开始")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(20)
            } else if filteredEntries.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("没有匹配“\(searchText)”的光标")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(20)
            } else {
                List(selection: Binding(
                    get: { controller.item?.id },
                    set: { newID in
                        guard let newID,
                              let entry = library.entry(id: newID) else { return }
                        controller.selectEntry(entry)
                    }
                )) {
                    if controller.preferences.libraryViewMode == .groupedByPack {
                        ForEach(groupedEntries) { group in
                            Section {
                                ForEach(group.entries) { entry in
                                    sidebarRowItem(entry)
                                }
                            } header: {
                                HStack(spacing: 6) {
                                    Text(group.title)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer()
                                    Text("\(group.entries.count)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                    if let packID = group.packID {
                                        Button {
                                            controller.applyPackEntriesDirectly(packID: packID)
                                        } label: {
                                            Image(systemName: "play.circle")
                                                .font(.caption)
                                        }
                                        .buttonStyle(.plain)
                                        .help("应用本包全部可应用角色")

                                        Button {
                                            controller.presentExportCapePanelForPack(packID: packID, packName: group.title)
                                        } label: {
                                            Image(systemName: "square.and.arrow.up")
                                                .font(.caption)
                                        }
                                        .buttonStyle(.plain)
                                        .help("导出本包为 .cape")
                                    }
                                }
                            }
                        }
                    } else {
                        ForEach(filteredEntries) { entry in
                            sidebarRowItem(entry)
                        }
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }

            Divider()
                .opacity(0.4)

            HStack {
                Text("共 \(library.entries.count) 个光标")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    chooseFile()
                } label: {
                    Label("导入…", systemImage: "plus.circle")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    @ViewBuilder
    private func sidebarRowItem(_ entry: LibraryEntry) -> some View {
        sidebarRow(entry)
            .tag(entry.id)
            .contextMenu {
                Button("预览试玩") {
                    controller.selectEntry(entry)
                }
                Button((entry.role ?? .arrow).applyActionTitle) {
                    controller.selectEntry(entry)
                    controller.apply()
                }
                .disabled(!entry.isApplicableInMVP || !controller.canApply(role: entry.role ?? .arrow))
                if let appliedRole = controller.appliedRole(for: entry) {
                    Button(appliedRole.restoreActionTitle) {
                        controller.restore(role: appliedRole)
                    }
                }
                Button("校准热点…") {
                    controller.selectEntry(entry)
                    controller.isCalibrating = true
                }
                Divider()
                Button("从库中移除", role: .destructive) {
                    controller.removeEntry(entry)
                }
            }
    }

    private func sidebarRow(_ entry: LibraryEntry) -> some View {
        let summary = controller.summary(for: entry)
        let isApplied = controller.appliedRole(for: entry) != nil

        return HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                if let summary {
                    Image(nsImage: summary.thumbnail)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .padding(5)
                } else {
                    Image(systemName: "cursorarrow")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(entry.fileName)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if summary?.needsCalibration == true && entry.hotspotX == nil {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .help("原始热点越界，建议校准")
                    }
                }

                HStack(spacing: 5) {
                    if let role = entry.role {
                        Text(role.shortBadgeName)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(role.isApplicableInMVP ? Color.accentColor : Color.secondary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(
                                (role.isApplicableInMVP ? Color.accentColor : Color.secondary).opacity(0.14),
                                in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                            )
                    }
                    if let summary {
                        Text("\(summary.width)×\(summary.height)")
                        Text("·")
                        Text(summary.isVector ? "矢量" : (summary.isAnimated ? "动画 \(summary.frameCount)帧" : "静态"))
                    } else {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(entry.byteCount), countStyle: .file))
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)

                if let packName = entry.packName {
                    Text(entry.schemeName.map { "\(packName) · \($0)" } ?? packName)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 4)

            if isApplied {
                Text("已应用")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.green.opacity(0.15), in: Capsule())
            }
        }
        .padding(.vertical, 3)
    }

    private var detailWorkspace: some View {
        VStack(spacing: 10) {
            feedbackBanners

            if let item = controller.item {
                CursorPlaygroundView(
                    item: item,
                    isApplied: controller.isCurrentItemApplied,
                    isMirrored: controller.preferences.isLeftHandedMode && item.targetRole.shouldMirrorInLeftHandedMode,
                    onCalibrate: { controller.isCalibrating = true }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                inspectorActionBar(item)
            } else {
                emptyStageDropZone
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(14)
    }

    @ViewBuilder
    private var feedbackBanners: some View {
        if controller.isImporting {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("正在解压与解析指针包，并校验路径安全…")
                    .font(.callout)
                Spacer()
                if controller.canCancelImport {
                    Button("取消") {
                        controller.cancelActiveImport()
                    }
                    .auraGlassButtonStyle(prominent: false)
                }
            }
            .padding(10)
            .auraGlassCard(cornerRadius: 12, style: .subtle)
        }

        if let report = controller.importReport {
            ImportReportView(
                report: report,
                onImportDuplicateCopy: report.canImportDuplicateCopy ? {
                    controller.importDuplicatePackCopies()
                } : nil,
                onDismiss: {
                    controller.dismissImportReport()
                }
            )
        }

        if let crashNotice = controller.crashRecoveryNotice {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.shield.fill")
                    .foregroundStyle(.orange)
                Text(crashNotice)
                    .font(.callout)
                Spacer()
                if controller.canReapplyAfterCrash {
                    Button("重新应用上次光标") {
                        controller.reapplyLastEntryAfterCrash()
                    }
                    .auraGlassButtonStyle(prominent: false)
                }
                Button {
                    controller.dismissCrashRecoveryNotice()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .auraGlassCard(cornerRadius: 12, style: .tinted(.orange))
        }

        if let conflict = controller.accessibilityPointerConflict {
            HStack(spacing: 10) {
                Image(systemName: "paintbrush.pointed.fill")
                    .foregroundStyle(.orange)
                Text(conflict.summaryMessage)
                    .font(.caption)
                Spacer()
                Button("打开辅助功能设置") {
                    controller.openAccessibilityDisplaySettings()
                }
                .auraGlassButtonStyle(prominent: false)
                Button("重新检测") {
                    controller.refreshAccessibilityPointerConflict()
                }
                .auraGlassButtonStyle(prominent: false)
            }
            .padding(10)
            .auraGlassCard(cornerRadius: 12, style: .tinted(.orange))
        }

        if let healthNotice = controller.healthState.noticeText {
            let isUnavailable = !controller.healthState.canApply
            HStack(spacing: 10) {
                Image(systemName: isUnavailable ? "xmark.shield.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(isUnavailable ? Color.red : Color.orange)
                Text(healthNotice)
                    .font(.caption)
                Spacer()
                Button("重新检测") {
                    controller.runHealthCheck()
                }
                .auraGlassButtonStyle(prominent: false)
            }
            .padding(10)
            .auraGlassCard(cornerRadius: 12, style: .tinted(isUnavailable ? .red : .orange))
        }

        if let loginNotice = loginItemManager.externalNotice {
            HStack(spacing: 10) {
                Image(systemName: "power.circle.fill")
                    .foregroundStyle(.orange)
                Text(loginNotice)
                    .font(.caption)
                Spacer()
                if case .requiresApproval = loginItemManager.status {
                    Button("打开系统设置") {
                        loginItemManager.openSystemSettings()
                    }
                    .auraGlassButtonStyle(prominent: false)
                } else {
                    Button("重新开启") {
                        controller.setLaunchAtLogin(true)
                    }
                    .auraGlassButtonStyle(prominent: false)
                }
                Button {
                    loginItemManager.dismissNotice()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .auraGlassCard(cornerRadius: 12, style: .subtle)
        }

        if let lifecycleNotice = controller.lifecycleNotice {
            HStack(spacing: 10) {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(Color.accentColor)
                Text(lifecycleNotice)
                    .font(.caption)
                Spacer()
                Button {
                    controller.dismissLifecycleNotice()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .auraGlassCard(cornerRadius: 10, style: .subtle)
        }

        if let request = controller.duplicateRequest {
            HStack(spacing: 12) {
                Image(systemName: "doc.on.doc.fill")
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("已存在相同内容")
                        .font(.callout.weight(.semibold))
                    Text("“\(request.sourceURL.lastPathComponent)”与库中的“\(request.existing.fileName)”内容相同。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("保留现有（含已校准热点）") {
                    controller.keepExistingDuplicate()
                }
                .auraGlassButtonStyle(prominent: false)
                Button("导入副本") {
                    controller.importDuplicateCopy()
                }
                .auraGlassButtonStyle(prominent: true)
            }
            .padding(12)
            .auraGlassCard(cornerRadius: 12, style: .regular)
        }

        if !controller.results.isEmpty && controller.duplicateRequest == nil {
            HStack(alignment: .center, spacing: 10) {
                let hasErrors = controller.results.contains(where: \.isError)
                if !hasErrors && controller.results.count > 1 {
                    Label(
                        "已处理 \(controller.results.count) 个文件：" + controller.results.map(\.fileName).joined(separator: "、"),
                        systemImage: "checkmark.circle.fill"
                    )
                    .foregroundStyle(.secondary)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(controller.results) { result in
                            Label(
                                "\(result.fileName)：\(result.message)",
                                systemImage: result.isError ? "xmark.octagon.fill" : "checkmark.circle.fill"
                            )
                            .foregroundStyle(result.isError ? Color.red : Color.secondary)
                            .font(.caption)
                        }
                    }
                }
                Spacer()
                Button {
                    controller.dismissResults()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .auraGlassCard(cornerRadius: 10, style: .subtle)
        }

        if let error = controller.errorMessage {
            HStack(spacing: 10) {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.callout)
                Spacer()
                Button {
                    controller.dismissError()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .auraGlassCard(cornerRadius: 12, style: .tinted(.red))
        }
    }

    private var emptyStageDropZone: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: "cursorarrow.rays")
                    .font(.system(size: 32))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(spacing: 6) {
                Text("拖入 .cur / .ani / .svg / .cape、指针包文件夹或 .zip 压缩包")
                    .font(.title2.bold())
                Text("导入后可在 Live Cursor Playground 中安全试玩，矢量光标自动按 1x/2x/3x 高清渲染，校准热点后即可应用到系统光标（支持箭头、文本、手型、等待、调整等 13 个角色）。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            Button("选择光标文件、文件夹或 ZIP…") {
                chooseFile()
            }
            .auraGlassButtonStyle(prominent: true)
            .controlSize(.large)

            Text("支持单个/多个 .cur、.ani、.svg、.cape、含 Install.inf 的文件夹及 .zip 指针压缩包")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .auraGlassCard(cornerRadius: 20, style: .subtle)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    Color.secondary.opacity(0.35),
                    style: StrokeStyle(lineWidth: 1.5, dash: [8, 6])
                )
        )
    }

    private func inspectorActionBar(_ item: ImportedCursor) -> some View {
        let targetRole = item.targetRole
        let canApply = item.isApplicableInMVP && controller.canApply(role: targetRole)
        let packCoreEntries = controller.corePackEntries(for: item).filter { controller.canApply(role: $0.role) }
        let roleNotice = controller.capabilityNotice(for: targetRole)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(item.displayName)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if let role = item.role {
                    Text(role.displayName)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(role.isSystemApplicable ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            (role.isSystemApplicable ? Color.accentColor : Color.secondary).opacity(0.14),
                            in: Capsule()
                        )
                        .fixedSize(horizontal: true, vertical: false)
                }

                if item.needsCalibration {
                    Label("热点越界，暂用中心", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: true, vertical: false)
                } else {
                    Label("热点有效", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Spacer(minLength: 8)

                if let badge = item.asset.multiScaleBadge {
                    Text(badge)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(item.asset.isVector ? Color.purple : Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            (item.asset.isVector ? Color.purple : Color.accentColor).opacity(0.14),
                            in: Capsule()
                        )
                        .fixedSize(horizontal: true, vertical: false)
                }

                HStack(spacing: 8) {
                    Text("\(item.asset.width)×\(item.asset.height) \(item.asset.isVector ? "pt" : "px")")
                    Text("·")
                    Text("热点 (\(Int(item.hotspot.x)), \(Int(item.hotspot.y)))")
                    Text("·")
                    Text(ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file))
                    if let ani = item.asset.aniFile {
                        Text("·")
                        Text("\(ani.frameCount) 帧 / \(String(format: "%.2f", ani.totalDuration))s")
                    } else if let cur = item.asset.curFile, cur.images.count > 1 {
                        Text("·")
                        Text("\(cur.images.count) 尺寸")
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }

            if let currentSize = item.asset.svgLogicalSize {
                HStack(spacing: 8) {
                    Text("逻辑尺寸")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(SvgFile.presetLogicalSizes, id: \.self) { preset in
                        Button("\(preset) pt") {
                            controller.updateLogicalSize(preset)
                        }
                        .font(.caption.monospacedDigit())
                        .controlSize(.small)
                        .auraGlassButtonStyle(prominent: currentSize == preset)
                    }
                    Stepper(
                        value: Binding(
                            get: { currentSize },
                            set: { controller.updateLogicalSize($0) }
                        ),
                        in: SvgFile.minLogicalSize...SvgFile.maxLogicalSize,
                        step: 2
                    ) {
                        Text("\(currentSize) pt")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .controlSize(.small)
                    .help("在 \(SvgFile.minLogicalSize)–\(SvgFile.maxLogicalSize) pt 范围内自定义矢量光标逻辑尺寸")
                    Spacer()
                }
            }

            HStack(spacing: 10) {
                if !item.isApplicableInMVP {
                    Label("macOS 无对应系统光标（已保存，可试玩与校准）", systemImage: "tray.full.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let roleNotice {
                    Label(roleNotice, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else if let ani = item.asset.aniFile {
                    aniNotices(ani)
                }

                Spacer(minLength: 8)

                AuraGlassContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        if packCoreEntries.count >= 2 && controller.healthState.canApply {
                            Button("应用本包全部角色（\(packCoreEntries.count)）") {
                                controller.applyPackCoreRoles()
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: false)
                        }

                        if item.isApplicableInMVP {
                            Button("导出 .cape…") {
                                controller.presentExportCapePanelForCurrentPack()
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: false)
                        }

                        if item.needsCalibration {
                            Button("校准热点…") {
                                controller.isCalibrating = true
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: true)

                            Button("仍要应用（中心热点）") {
                                controller.apply()
                            }
                            .disabled(!canApply)
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: false)
                        } else {
                            Button("校准热点…") {
                                controller.isCalibrating = true
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: false)

                            Button(controller.isCurrentItemApplied ? "重新应用" : targetRole.applyActionTitle) {
                                controller.apply()
                            }
                            .disabled(!canApply)
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: true)
                        }

                        if controller.isCurrentItemApplied {
                            Button(targetRole.restoreActionTitle) {
                                controller.restore(role: targetRole)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: false)
                        } else if controller.hasAnyAppliedCursor {
                            Button(controller.appliedRolesOrdered.count > 1 ? "恢复全部光标" : "恢复系统光标") {
                                controller.restore()
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: false)
                        }
                    }
                }
            }
        }
        .padding(14)
        .auraGlassCard(cornerRadius: 16, style: .regular)
    }

    @ViewBuilder
    private func aniNotices(_ ani: AniFile) -> some View {
        let notes: [String] = [
            ani.usesFallbackRate ? "未带有效速率，按 100ms/帧" : nil,
            ani.hotspotsDiffer ? "各帧热点不一致，统一用首帧" : nil,
            ani.hasMixedSizes ? "各帧尺寸不一致，已对齐最大帧" : nil
        ].compactMap { $0 }

        if !notes.isEmpty {
            Text(notes.joined(separator: " · "))
                .font(.caption2)
                .foregroundStyle(.orange)
        }
    }

    private var systemStatusCapsule: some View {
        let appliedRoles = controller.appliedRolesOrdered
        let dotColor: Color
        let style: GlassSurfaceStyle
        let tooltip: String

        if !controller.healthState.canApply {
            dotColor = .red
            style = .tinted(.red)
            tooltip = controller.healthState.noticeText ?? "CGS 引擎不可用"
        } else if let activeRule = controller.activeAppRule {
            dotColor = .orange
            style = .tinted(.orange)
            tooltip = "已触发按应用规则：\(activeRule.appName)（\(activeRule.actionSummary)）"
        } else if !appliedRoles.isEmpty {
            dotColor = .green
            style = .tinted(.green)
            tooltip = appliedRoles.map { role in
                "\(role.shortBadgeName)：\(controller.appliedDisplayName(for: role) ?? "已自定义")"
            }.joined(separator: "\n")
        } else if case .readyWithNotice = controller.healthState {
            dotColor = .orange
            style = .tinted(.orange)
            tooltip = controller.healthState.noticeText ?? "当前环境未测试"
        } else {
            dotColor = .secondary.opacity(0.5)
            style = .subtle
            tooltip = "全部系统光标保持默认"
        }

        return HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)

            if !controller.healthState.canApply {
                Text("引擎受限：默认光标")
                    .lineLimit(1)
            } else if let activeRule = controller.activeAppRule {
                Text("规则生效：\(activeRule.appName)")
                    .lineLimit(1)
            } else if !appliedRoles.isEmpty {
                if appliedRoles.count <= 3 {
                    HStack(spacing: 4) {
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
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .auraGlassSurface(style: style, in: Capsule())
        .help(tooltip)
    }

    private var globalDropOverlay: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Color.accentColor)
                Text("松开以导入 .cur / .ani / .svg、文件夹或 .zip")
                    .font(.title3.bold())
                Text("不会打断当前预览或已应用的系统光标")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(32)
            .auraGlassCard(cornerRadius: 20, style: .prominent)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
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
