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
    @Environment(\.locale) private var locale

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
        let _ = locale
        VStack(alignment: .leading, spacing: AuraSpacing.md) {
            AuraSheetHeader(
                title: AuraL10n.sheets("sheets.app_rules.title"),
                subtitle: AuraL10n.sheets("sheets.app_rules.subtitle"),
                icon: "app.badge.checkmark",
                iconTint: AuraPalette.primaryAccent,
                trailing: {
                    Toggle(AuraL10n.sheets("sheets.app_rules.toggle_enable"), isOn: Binding(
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
                    text: AuraL10n.sheets("sheets.app_rules.active_banner", active.appName, active.actionSummary),
                    style: .tinted(AuraPalette.warning)
                )
            }

            HStack(spacing: AuraSpacing.sm) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(AuraL10n.sheets("sheets.app_rules.search_placeholder"), text: $searchQuery)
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
                    .help(AuraL10n.sheets("sheets.app_rules.clear_search"))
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
                Text(AuraL10n.sheets("sheets.app_rules.footer_privacy"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(AuraL10n.sheets("sheets.common.done")) {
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
        let headerTitle = trimmedQuery.isEmpty
            ? AuraL10n.sheets("sheets.app_rules.configured_header", filteredRules.count)
            : AuraL10n.sheets("sheets.app_rules.configured_header_filtered", filteredRules.count, controller.appRuleConfig.rules.count)
        return VStack(alignment: .leading, spacing: AuraSpacing.sm) {
            AuraSectionHeader(headerTitle) {
                Button {
                    chooseApplicationFile()
                } label: {
                    Label(AuraL10n.sheets("sheets.app_rules.add_from_app"), systemImage: "plus")
                        .font(.caption)
                }
                .auraGlassButtonStyle(prominent: false)
            }

            if controller.appRuleConfig.rules.isEmpty {
                Text(AuraL10n.sheets("sheets.app_rules.empty_rules"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(AuraSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
            } else if filteredRules.isEmpty {
                Text(AuraL10n.sheets("sheets.app_rules.empty_rules_filtered", trimmedQuery))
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

                Picker(AuraL10n.sheets("sheets.app_rules.action_picker"), selection: Binding(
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
                .frame(width: 215)

                Button(role: .destructive) {
                    controller.removeAppRule(id: rule.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(AuraL10n.sheets("sheets.app_rules.delete_rule"))
            }

            if rule.mode == .applyEntry {
                let applicable = library.entries.filter { $0.isApplicableInMVP }
                let missing = AppCursorRuleEngine.isTargetMissing(
                    rule: rule,
                    availableEntryIDs: Set(applicable.map(\.id)),
                    availablePackIDs: []
                )
                if applicable.isEmpty {
                    Text(AuraL10n.sheets("sheets.app_rules.no_applicable_entries"))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    if missing {
                        HStack(spacing: 6) {
                            Label(AuraL10n.sheets("sheets.app_rules.missing_entry"), systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button(AuraL10n.sheets("sheets.app_rules.bind_to", applicable[0].fileName)) {
                                var updated = rule
                                updated.targetEntryID = applicable[0].id
                                updated.targetLabel = applicable[0].fileName
                                controller.upsertAppRule(updated)
                            }
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .font(.caption2)
                            .auraGlassButtonStyle(prominent: false)
                        }
                    }
                    Picker(AuraL10n.sheets("sheets.app_rules.target_cursor_picker"), selection: Binding(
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
                            Text(entry.role.map { AuraL10n.sheets("sheets.app_rules.entry_with_role", entry.fileName, $0.shortBadgeName) } ?? entry.fileName)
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
                    Text(AuraL10n.sheets("sheets.app_rules.no_packs"))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    if missing {
                        HStack(spacing: 6) {
                            Label(AuraL10n.sheets("sheets.app_rules.missing_pack"), systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button(AuraL10n.sheets("sheets.app_rules.bind_to", packs[0].name)) {
                                var updated = rule
                                updated.targetPackID = packs[0].id
                                updated.targetLabel = packs[0].name
                                controller.upsertAppRule(updated)
                            }
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .font(.caption2)
                            .auraGlassButtonStyle(prominent: false)
                        }
                    }
                    Picker(AuraL10n.sheets("sheets.app_rules.target_pack_picker"), selection: Binding(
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
                    Text(AuraL10n.sheets("sheets.app_rules.no_schemes"))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    if missing {
                        HStack(spacing: 6) {
                            Label(AuraL10n.sheets("sheets.app_rules.missing_scheme"), systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button(AuraL10n.sheets("sheets.app_rules.bind_to", schemes[0].name)) {
                                var updated = rule
                                updated.targetSchemeID = schemes[0].id
                                updated.targetLabel = schemes[0].name
                                controller.upsertAppRule(updated)
                            }
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .font(.caption2)
                            .auraGlassButtonStyle(prominent: false)
                        }
                    }
                    Picker(AuraL10n.sheets("sheets.app_rules.target_scheme_picker"), selection: Binding(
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
                            let key = scheme.roleCount == 1
                                ? "sheets.app_rules.scheme_option.one"
                                : "sheets.app_rules.scheme_option.other"
                            Text(AuraL10n.sheets(key, scheme.name, scheme.roleCount))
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
            AuraSectionHeader(AuraL10n.sheets("sheets.app_rules.running_header")) {
                Button(AuraL10n.sheets("sheets.app_rules.refresh_list")) {
                    refreshRunningApps()
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(AuraPalette.primaryAccent)
            }

            if filteredRunningApps.isEmpty {
                Text(trimmedQuery.isEmpty ? AuraL10n.sheets("sheets.app_rules.no_running_apps") : AuraL10n.sheets("sheets.app_rules.no_running_apps_filtered", trimmedQuery))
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
            AuraSectionHeader(AuraL10n.sheets("sheets.app_rules.installed_header", filteredInstalledApps.count)) {
                HStack(spacing: AuraSpacing.sm) {
                    if isScanningInstalledApps {
                        ProgressView()
                            .controlSize(.mini)
                    }
                    if trimmedQuery.isEmpty {
                        Button(showInstalledAppsSection ? AuraL10n.sheets("sheets.common.collapse") : AuraL10n.sheets("sheets.common.expand")) {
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
                    Text(isScanningInstalledApps
                         ? AuraL10n.sheets("sheets.app_rules.scanning_installed")
                         : (trimmedQuery.isEmpty
                            ? AuraL10n.sheets("sheets.app_rules.no_installed_apps")
                            : AuraL10n.sheets("sheets.app_rules.no_installed_apps_filtered", trimmedQuery)))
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
                                Button(AuraL10n.sheets("sheets.common.add")) {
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
            AuraSectionHeader(AuraL10n.sheets("sheets.app_rules.presets_header"))

            if filteredPresets.isEmpty {
                Text(AuraL10n.sheets("sheets.app_rules.no_presets_filtered", trimmedQuery))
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
                            Button(exists ? AuraL10n.sheets("sheets.common.added") : AuraL10n.sheets("sheets.common.add")) {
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
        panel.title = AuraL10n.sheets("sheets.app_rules.open_panel_title")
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
