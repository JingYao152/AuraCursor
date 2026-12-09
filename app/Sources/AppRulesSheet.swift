import AppKit
import SwiftUI
import UniformTypeIdentifiers

private struct InstalledAppCandidate: Identifiable, Hashable, Sendable {
    let id: String
    let bundleID: String
    let name: String
    let searchTokens: [String]
}

struct AppRulesSheet: View {
    @ObservedObject private var controller = CursorController.shared
    @ObservedObject private var library = CursorController.shared.library
    @Environment(\.dismiss) private var dismiss

    @State private var runningApps: [(bundleID: String, name: String)] = []
    @State private var installedApps: [InstalledAppCandidate] = []
    @State private var isScanningInstalledApps = false
    @State private var hasScannedInstalledApps = false
    @State private var showInstalledAppsSection = false
    @State private var scanTask: Task<Void, Never>?
    @State private var searchQuery: String = ""

    private var trimmedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredRules: [AppCursorRule] {
        guard !trimmedQuery.isEmpty else { return controller.appRuleConfig.rules }
        return controller.appRuleConfig.rules.filter { rule in
            let liveSchemeName = rule.targetSchemeID.flatMap { schemeID in
                controller.savedSchemes.first(where: { $0.id == schemeID })?.name
            } ?? ""
            return matchesSearch(
                trimmedQuery,
                candidates: [
                    rule.appName,
                    rule.bundleIdentifier,
                    rule.targetLabel ?? "",
                    liveSchemeName,
                    rule.mode.displayName,
                ]
            )
        }
    }

    private var filteredRunningApps: [(bundleID: String, name: String)] {
        guard !trimmedQuery.isEmpty else { return runningApps }
        return runningApps.filter { app in
            matchesSearch(trimmedQuery, candidates: [app.name, app.bundleID])
        }
    }

    private var filteredInstalledApps: [InstalledAppCandidate] {
        let runningSet = Set(runningApps.map { AppCursorRuleEngine.normalizeBundleID($0.bundleID) })
        let base = installedApps.filter { !runningSet.contains($0.id) && !hasRule(bundleID: $0.bundleID) }
        guard !trimmedQuery.isEmpty else { return base }
        return base.filter { app in
            matchesSearch(trimmedQuery, candidates: [app.name, app.bundleID] + app.searchTokens)
        }
    }

    private var filteredPresets: [AppCursorRulePreset] {
        guard !trimmedQuery.isEmpty else { return AppCursorRulePreset.recommended }
        return AppCursorRulePreset.recommended.filter { preset in
            matchesSearch(trimmedQuery, candidates: [preset.appName, preset.bundleIdentifier, preset.category])
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.md) {
            AuraSheetHeader(
                title: "按前台应用自动规则",
                subtitle: "无需额外系统权限：切入指定应用时自动回退系统默认、切换光标或整套方案，离开后自动恢复。",
                icon: "app.badge.checkmark",
                iconTint: AuraPalette.primaryAccent,
                trailing: {
                    Toggle("启用规则", isOn: Binding(
                        get: { controller.appRuleConfig.isEnabled },
                        set: { controller.setAppRulesGlobalEnabled($0) }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            )

            if let active = controller.activeAppRule {
                AuraBannerCard(
                    icon: "bolt.circle.fill",
                    tint: AuraPalette.warning,
                    text: "当前生效：\(active.appName)（\(active.actionSummary)）",
                    style: .tinted(AuraPalette.warning)
                )
            }

            HStack(spacing: AuraSpacing.sm) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("搜索应用名称、Bundle ID、方案或预设…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(.callout)
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("清空搜索")
                }
            }
            .padding(.horizontal, AuraSpacing.sm + 2)
            .padding(.vertical, 7)
            .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)

            ScrollView {
                VStack(alignment: .leading, spacing: AuraSpacing.md) {
                    configuredRulesSection
                    quickAddSection
                    installedAppsSection
                    recommendedPresetsSection
                }
                .padding(.vertical, 2)
            }

            HStack {
                Text("规则与本地应用列表仅在设备端处理，零网络请求、无需额外系统权限。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("完成") {
                    dismiss()
                }
                .auraGlassButtonStyle(prominent: true)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(AuraSpacing.lg + 2)
        .frame(width: 600, height: 560)
        .auraWindowGlassBackground()
        .onAppear {
            refreshRunningApps()
            startInstalledAppsScanIfNeeded()
        }
        .onDisappear {
            scanTask?.cancel()
            scanTask = nil
        }
    }

    private var configuredRulesSection: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.sm) {
            AuraSectionHeader("已配置规则（\(filteredRules.count)\(trimmedQuery.isEmpty ? "" : "/\(controller.appRuleConfig.rules.count)")）") {
                Button {
                    chooseApplicationFile()
                } label: {
                    Label("从 .app 添加…", systemImage: "plus")
                        .font(.caption)
                }
                .auraGlassButtonStyle(prominent: false)
            }

            if controller.appRuleConfig.rules.isEmpty {
                Text("尚未添加任何规则。可从下方“运行中的应用”、“本地已安装应用”或“推荐预设”一键添加。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(AuraSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
            } else if filteredRules.isEmpty {
                Text("没有匹配“\(trimmedQuery)”的已配置规则。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(AuraSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
            } else {
                VStack(spacing: AuraSpacing.sm) {
                    ForEach(filteredRules) { rule in
                        ruleRow(rule)
                    }
                }
            }
        }
    }

    private func ruleRow(_ rule: AppCursorRule) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Toggle("", isOn: Binding(
                    get: { rule.isEnabled },
                    set: { controller.toggleAppRule(id: rule.id, enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

                VStack(alignment: .leading, spacing: 1) {
                    Text(rule.appName)
                        .font(.callout.weight(.medium))
                    Text(rule.bundleIdentifier)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Picker("动作", selection: Binding(
                    get: { rule.mode },
                    set: { newMode in
                        var updated = rule
                        updated.mode = newMode
                        switch newMode {
                        case .fallbackToSystem:
                            updated.targetEntryID = nil
                            updated.targetPackID = nil
                            updated.targetSchemeID = nil
                            updated.targetLabel = nil
                        case .applyEntry:
                            updated.targetPackID = nil
                            updated.targetSchemeID = nil
                            if updated.targetEntryID == nil,
                               let first = library.entries.first(where: { $0.isApplicableInMVP }) {
                                updated.targetEntryID = first.id
                                updated.targetLabel = first.fileName
                            }
                        case .applyPack:
                            updated.targetEntryID = nil
                            updated.targetSchemeID = nil
                            if updated.targetPackID == nil,
                               let firstPack = controller.availablePacksForRules.first {
                                updated.targetPackID = firstPack.id
                                updated.targetLabel = firstPack.name
                            }
                        case .applyScheme:
                            updated.targetEntryID = nil
                            updated.targetPackID = nil
                            if updated.targetSchemeID == nil,
                               let firstScheme = controller.savedSchemes.first {
                                updated.targetSchemeID = firstScheme.id
                                updated.targetLabel = firstScheme.name
                            }
                        }
                        controller.upsertAppRule(updated)
                    }
                )) {
                    ForEach(AppRuleActionMode.allCases, id: \.self) { mode in
                        Text(mode.displayName)
                            .tag(mode)
                            .selectionDisabled(mode == .applyScheme && controller.savedSchemes.isEmpty && rule.mode != .applyScheme)
                    }
                }
                .labelsHidden()
                .frame(width: 165)

                Button(role: .destructive) {
                    controller.removeAppRule(id: rule.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("删除规则")
            }

            if rule.mode == .applyEntry {
                let applicable = library.entries.filter { $0.isApplicableInMVP }
                let missing = AppCursorRuleEngine.isTargetMissing(
                    rule: rule,
                    availableEntryIDs: Set(applicable.map(\.id)),
                    availablePackIDs: []
                )
                if applicable.isEmpty {
                    Text("光标库中暂无可应用的光标条目，请先导入光标。")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    if missing {
                        HStack(spacing: 6) {
                            Label("原目标光标已从库中移除", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button("绑定为 \(applicable[0].fileName)") {
                                var updated = rule
                                updated.targetEntryID = applicable[0].id
                                updated.targetLabel = applicable[0].fileName
                                controller.upsertAppRule(updated)
                            }
                            .font(.caption2)
                            .auraGlassButtonStyle(prominent: false)
                        }
                    }
                    Picker("目标光标", selection: Binding(
                        get: {
                            if let id = rule.targetEntryID, applicable.contains(where: { $0.id == id }) {
                                return id
                            }
                            return applicable[0].id
                        },
                        set: { newID in
                            var updated = rule
                            updated.targetEntryID = newID
                            updated.targetLabel = library.entry(id: newID)?.fileName
                            controller.upsertAppRule(updated)
                        }
                    )) {
                        ForEach(applicable) { entry in
                            Text(entry.role.map { "\(entry.fileName)（\($0.shortBadgeName)）" } ?? entry.fileName)
                                .tag(entry.id)
                        }
                    }
                    .font(.caption)
                }
            } else if rule.mode == .applyPack {
                let packs = controller.availablePacksForRules
                let missing = AppCursorRuleEngine.isTargetMissing(
                    rule: rule,
                    availableEntryIDs: [],
                    availablePackIDs: Set(packs.map(\.id))
                )
                if packs.isEmpty {
                    Text("光标库中暂无指针包，请先导入含 Install.inf 的文件夹或 .zip 包。")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    if missing {
                        HStack(spacing: 6) {
                            Label("原目标指针包已从库中移除", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button("绑定为 \(packs[0].name)") {
                                var updated = rule
                                updated.targetPackID = packs[0].id
                                updated.targetLabel = packs[0].name
                                controller.upsertAppRule(updated)
                            }
                            .font(.caption2)
                            .auraGlassButtonStyle(prominent: false)
                        }
                    }
                    Picker("目标指针包", selection: Binding(
                        get: {
                            if let id = rule.targetPackID, packs.contains(where: { $0.id == id }) {
                                return id
                            }
                            return packs[0].id
                        },
                        set: { newPackID in
                            var updated = rule
                            updated.targetPackID = newPackID
                            updated.targetLabel = packs.first(where: { $0.id == newPackID })?.name
                            controller.upsertAppRule(updated)
                        }
                    )) {
                        ForEach(packs, id: \.id) { pack in
                            Text(pack.name).tag(pack.id)
                        }
                    }
                    .font(.caption)
                }
            } else if rule.mode == .applyScheme {
                let schemes = controller.savedSchemes
                let missing = AppCursorRuleEngine.isTargetMissing(
                    rule: rule,
                    availableEntryIDs: [],
                    availablePackIDs: [],
                    availableSchemeIDs: Set(schemes.map(\.id))
                )
                if schemes.isEmpty {
                    Text("暂无已保存方案，请先在主界面“方案”菜单保存当前光标配置。")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    if missing {
                        HStack(spacing: 6) {
                            Label("原目标方案已从列表中移除", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button("绑定为 \(schemes[0].name)") {
                                var updated = rule
                                updated.targetSchemeID = schemes[0].id
                                updated.targetLabel = schemes[0].name
                                controller.upsertAppRule(updated)
                            }
                            .font(.caption2)
                            .auraGlassButtonStyle(prominent: false)
                        }
                    }
                    Picker("目标方案", selection: Binding(
                        get: {
                            if let id = rule.targetSchemeID, schemes.contains(where: { $0.id == id }) {
                                return id
                            }
                            return schemes[0].id
                        },
                        set: { newSchemeID in
                            var updated = rule
                            updated.targetSchemeID = newSchemeID
                            updated.targetLabel = schemes.first(where: { $0.id == newSchemeID })?.name
                            controller.upsertAppRule(updated)
                        }
                    )) {
                        ForEach(schemes) { scheme in
                            Text("\(scheme.name)（\(scheme.roleCount) 角色）")
                                .tag(scheme.id)
                        }
                    }
                    .font(.caption)
                }
            }
        }
        .padding(AuraSpacing.sm + 2)
        .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
    }

    private var quickAddSection: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.xs + 2) {
            AuraSectionHeader("从当前运行中的应用添加") {
                Button("刷新列表") {
                    refreshRunningApps()
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(AuraPalette.primaryAccent)
            }

            if filteredRunningApps.isEmpty {
                Text(trimmedQuery.isEmpty ? "未检测到其他常规运行中的应用。" : "没有匹配“\(trimmedQuery)”的运行中应用。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AuraSpacing.xs + 2) {
                        ForEach(filteredRunningApps, id: \.bundleID) { app in
                            let exists = hasRule(bundleID: app.bundleID)
                            Button {
                                controller.upsertAppRule(AppCursorRule(
                                    bundleIdentifier: app.bundleID,
                                    appName: app.name,
                                    mode: .fallbackToSystem
                                ))
                            } label: {
                                Label(app.name, systemImage: exists ? "checkmark.circle.fill" : "plus.circle")
                                    .font(.caption)
                            }
                            .disabled(exists)
                            .auraGlassButtonStyle(prominent: false)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var installedAppsSection: some View {
        let shouldShowBody = !trimmedQuery.isEmpty || showInstalledAppsSection
        VStack(alignment: .leading, spacing: AuraSpacing.xs + 2) {
            AuraSectionHeader("本地已安装应用（\(filteredInstalledApps.count)）") {
                HStack(spacing: AuraSpacing.sm) {
                    if isScanningInstalledApps {
                        ProgressView()
                            .controlSize(.mini)
                    }
                    if trimmedQuery.isEmpty {
                        Button(showInstalledAppsSection ? "收起" : "展开") {
                            showInstalledAppsSection.toggle()
                        }
                        .font(.caption)
                        .buttonStyle(.plain)
                        .foregroundStyle(AuraPalette.primaryAccent)
                    }
                }
            }

            if shouldShowBody {
                if filteredInstalledApps.isEmpty {
                    Text(isScanningInstalledApps ? "正在扫描本地应用目录…" : (trimmedQuery.isEmpty ? "暂无可补充的已安装应用。" : "没有匹配“\(trimmedQuery)”的本地已安装应用。"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AuraSpacing.sm) {
                        ForEach(filteredInstalledApps.prefix(40)) { app in
                            HStack(spacing: AuraSpacing.sm) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(app.name)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                    Text(app.bundleID)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button("添加") {
                                    controller.upsertAppRule(AppCursorRule(
                                        bundleIdentifier: app.bundleID,
                                        appName: app.name,
                                        mode: .fallbackToSystem
                                    ))
                                }
                                .font(.caption)
                                .auraGlassButtonStyle(prominent: false)
                            }
                            .padding(AuraSpacing.sm)
                            .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
                        }
                    }
                }
            }
        }
    }

    private var recommendedPresetsSection: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.xs + 2) {
            AuraSectionHeader("推荐预设（远程桌面 / 虚拟机 / 设计软件）")

            if filteredPresets.isEmpty {
                Text("没有匹配“\(trimmedQuery)”的推荐预设。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AuraSpacing.sm) {
                    ForEach(filteredPresets) { preset in
                        let exists = hasRule(bundleID: preset.bundleIdentifier)
                        HStack(spacing: AuraSpacing.sm) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(preset.appName)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                Text(preset.category)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(exists ? "已添加" : "添加") {
                                controller.addRecommendedPreset(preset)
                            }
                            .font(.caption)
                            .disabled(exists)
                            .auraGlassButtonStyle(prominent: !exists)
                        }
                        .padding(AuraSpacing.sm)
                        .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
                    }
                }
            }
        }
    }

    private func matchesSearch(_ query: String, candidates: [String]) -> Bool {
        candidates.contains { candidate in
            !candidate.isEmpty && candidate.localizedCaseInsensitiveContains(query)
        }
    }

    private func hasRule(bundleID: String) -> Bool {
        let normalized = AppCursorRuleEngine.normalizeBundleID(bundleID)
        return controller.appRuleConfig.rules.contains {
            AppCursorRuleEngine.normalizeBundleID($0.bundleIdentifier) == normalized
        }
    }

    private func refreshRunningApps() {
        let selfID = Bundle.main.bundleIdentifier.map(AppCursorRuleEngine.normalizeBundleID)
        var seen: Set<String> = []
        runningApps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> (String, String)? in
                guard let id = app.bundleIdentifier,
                      let name = app.localizedName,
                      !id.isEmpty else { return nil }
                let norm = AppCursorRuleEngine.normalizeBundleID(id)
                guard norm != selfID, seen.insert(norm).inserted else { return nil }
                return (id, name)
            }
            .sorted { $0.1.localizedCaseInsensitiveCompare($1.1) == .orderedAscending }
    }

    private func startInstalledAppsScanIfNeeded() {
        guard !hasScannedInstalledApps, !isScanningInstalledApps else { return }
        scanTask?.cancel()
        isScanningInstalledApps = true
        let selfID = Bundle.main.bundleIdentifier.map(AppCursorRuleEngine.normalizeBundleID)

        scanTask = Task.detached(priority: .utility) {
            let discovered = Self.scanLocalApplicationDirectories(excludingSelfBundleID: selfID)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                installedApps = discovered
                isScanningInstalledApps = false
                hasScannedInstalledApps = true
            }
        }
    }

    private nonisolated static func scanLocalApplicationDirectories(excludingSelfBundleID selfID: String?) -> [InstalledAppCandidate] {
        let fm = FileManager.default
        let roots: [URL] = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
        ]

        var visitedRealPaths: Set<String> = []
        var byBundleID: [String: InstalledAppCandidate] = [:]

        func inspectDirectory(_ dirURL: URL, depth: Int) {
            guard depth <= 2, !Task.isCancelled else { return }
            guard let contents = try? fm.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { return }

            for itemURL in contents {
                if Task.isCancelled { return }
                let resolvedURL = itemURL.resolvingSymlinksInPath()
                let resolvedPath = resolvedURL.path
                guard visitedRealPaths.insert(resolvedPath).inserted else { continue }

                if itemURL.pathExtension.caseInsensitiveCompare("app") == .orderedSame {
                    guard let bundle = Bundle(url: resolvedURL),
                          let bundleID = bundle.bundleIdentifier,
                          !bundleID.isEmpty else { continue }
                    let normID = AppCursorRuleEngine.normalizeBundleID(bundleID)
                    guard normID != selfID else { continue }

                    let localizedName = (bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String)
                        ?? (bundle.localizedInfoDictionary?["CFBundleName"] as? String)
                    let displayName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    let bundleName = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                    let fileName = itemURL.deletingPathExtension().lastPathComponent
                    let chosenName = [localizedName, displayName, bundleName, fileName]
                        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .first { !$0.isEmpty } ?? bundleID

                    let tokens = Array(Set([localizedName, displayName, bundleName, fileName].compactMap { $0 }))
                    if byBundleID[normID] == nil {
                        byBundleID[normID] = InstalledAppCandidate(
                            id: normID,
                            bundleID: bundleID,
                            name: chosenName,
                            searchTokens: tokens
                        )
                    }
                    // 不进入 .app/Contents/ 内部
                    continue
                }

                // 仅浅层深入非 .app 子目录（例如 /Applications/Utilities 或 /System/Applications/Utilities）
                if depth < 2 {
                    let isDir = (try? resolvedURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    if isDir {
                        inspectDirectory(resolvedURL, depth: depth + 1)
                    }
                }
            }
        }

        for root in roots {
            inspectDirectory(root, depth: 1)
        }

        return byBundleID.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private func chooseApplicationFile() {
        let panel = NSOpenPanel()
        panel.title = "选择要配置光标规则的应用"
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return }
        let appName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        controller.upsertAppRule(AppCursorRule(
            bundleIdentifier: bundleID,
            appName: appName,
            mode: .fallbackToSystem
        ))
    }
}
