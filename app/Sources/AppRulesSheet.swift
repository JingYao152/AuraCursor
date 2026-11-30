import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AppRulesSheet: View {
    @ObservedObject private var controller = CursorController.shared
    @ObservedObject private var library = CursorController.shared.library
    @Environment(\.dismiss) private var dismiss

    @State private var runningApps: [(bundleID: String, name: String)] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("按前台应用自动规则")
                        .font(.title3.bold())
                    Text("零辅助功能权限：切入指定应用时自动回退系统默认或切换光标，离开后自动恢复原自定义光标。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("启用规则", isOn: Binding(
                    get: { controller.appRuleConfig.isEnabled },
                    set: { controller.setAppRulesGlobalEnabled($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            if let active = controller.activeAppRule {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.circle.fill")
                        .foregroundStyle(.orange)
                    Text("当前生效：\(active.appName)（\(active.actionSummary)）")
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .padding(8)
                .auraGlassCard(cornerRadius: 10, style: .tinted(.orange))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    configuredRulesSection
                    quickAddSection
                    recommendedPresetsSection
                }
            }

            HStack {
                Text("规则仅保存在本地，零网络请求、零 TCC 隐私权限。")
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
        .padding(18)
        .frame(width: 580, height: 520)
        .onAppear {
            refreshRunningApps()
        }
    }

    private var configuredRulesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("已配置规则（\(controller.appRuleConfig.rules.count)）")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    chooseApplicationFile()
                } label: {
                    Label("从 .app 添加…", systemImage: "plus")
                        .font(.caption)
                }
                .auraGlassButtonStyle(prominent: false)
            }

            if controller.appRuleConfig.rules.isEmpty {
                Text("尚未添加任何规则。可从下方“推荐预设”或“运行中的应用”一键添加。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .auraGlassCard(cornerRadius: 10, style: .subtle)
            } else {
                VStack(spacing: 8) {
                    ForEach(controller.appRuleConfig.rules) { rule in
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
                        if newMode == .fallbackToSystem {
                            updated.targetEntryID = nil
                            updated.targetPackID = nil
                            updated.targetLabel = nil
                        } else if newMode == .applyEntry, updated.targetEntryID == nil,
                                  let first = library.entries.first(where: { $0.isApplicableInMVP }) {
                            updated.targetEntryID = first.id
                            updated.targetPackID = nil
                            updated.targetLabel = first.fileName
                        } else if newMode == .applyPack, updated.targetPackID == nil,
                                  let firstPack = controller.availablePacksForRules.first {
                            updated.targetPackID = firstPack.id
                            updated.targetEntryID = nil
                            updated.targetLabel = firstPack.name
                        }
                        controller.upsertAppRule(updated)
                    }
                )) {
                    ForEach(AppRuleActionMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 155)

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
            }
        }
        .padding(10)
        .auraGlassCard(cornerRadius: 10, style: .subtle)
    }

    private var quickAddSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("从当前运行中的应用添加")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("刷新列表") {
                    refreshRunningApps()
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
            }

            if runningApps.isEmpty {
                Text("未检测到其他常规运行中的应用。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(runningApps, id: \.bundleID) { app in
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

    private var recommendedPresetsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("推荐预设（远程桌面 / 虚拟机 / 设计软件）")
                .font(.subheadline.weight(.semibold))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(AppCursorRulePreset.recommended) { preset in
                    let exists = hasRule(bundleID: preset.bundleIdentifier)
                    HStack(spacing: 8) {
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
                    .padding(8)
                    .auraGlassCard(cornerRadius: 10, style: .subtle)
                }
            }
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
