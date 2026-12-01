import SwiftUI

struct LibrarySidebarView: View {
    @ObservedObject var controller: CursorController
    @ObservedObject var library: CursorLibrary
    @Binding var searchText: String
    let onChooseFile: () -> Void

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
        VStack(spacing: 0) {
            searchBar
            if !library.entries.isEmpty {
                filterBar
            }

            if library.entries.isEmpty {
                emptyLibraryView
            } else if filteredEntries.isEmpty {
                emptySearchView
            } else {
                entriesList
            }

            Divider()
                .opacity(0.35)

            footerBar
        }
    }

    private var searchBar: some View {
        HStack(spacing: AuraSpacing.sm) {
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
        .padding(.horizontal, AuraSpacing.sm + 2)
        .padding(.vertical, 7)
        .auraGlassCard(cornerRadius: AuraRadius.sm, style: .subtle)
        .padding(.horizontal, AuraSpacing.md)
        .padding(.top, AuraSpacing.sm + 2)
        .padding(.bottom, AuraSpacing.xs + 2)
    }

    private var filterBar: some View {
        HStack(spacing: AuraSpacing.xs + 2) {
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
            .foregroundStyle(AuraPalette.primaryAccent)
            .help(controller.preferences.libraryViewMode == .groupedByPack ? "当前：按指针包分组（点击切为平铺）" : "当前：全部列表（点击切为按包分组）")
        }
        .padding(.horizontal, AuraSpacing.md)
        .padding(.bottom, AuraSpacing.xs + 2)
    }

    private var entriesList: some View {
        List(selection: Binding(
            get: { controller.item?.id },
            set: { newID in
                guard let newID, let entry = library.entry(id: newID) else { return }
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
                        groupHeader(group)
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

    private func groupHeader(_ group: LibraryPackGroup) -> some View {
        HStack(spacing: AuraSpacing.xs + 2) {
            Text(group.title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            Text("\(group.entries.count)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            if let packID = group.packID {
                let packApplicable = group.entries.contains(where: \.isApplicableInMVP)
                Button {
                    controller.applyPackEntriesDirectly(packID: packID)
                } label: {
                    Image(systemName: "play.circle")
                        .font(.caption)
                        .frame(minWidth: 22, minHeight: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!controller.healthState.canApply || !packApplicable)
                .accessibilityLabel("应用「\(group.title)」全部可应用角色")
                .help(controller.healthState.canApply ? "应用本包全部可应用角色" : (controller.healthState.noticeText ?? "当前引擎不可用"))

                Button {
                    controller.presentExportCapePanelForPack(packID: packID, packName: group.title)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption)
                        .frame(minWidth: 22, minHeight: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!packApplicable)
                .accessibilityLabel("导出「\(group.title)」为 .cape")
                .help("导出本包为 .cape")
            }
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
                Menu("指定系统角色") {
                    Picker("指定系统角色", selection: Binding<CursorRole?>(
                        get: { entry.role },
                        set: { controller.rebindEntryRole(entryID: entry.id, to: $0) }
                    )) {
                        Text("未指定（默认箭头）").tag(Optional<CursorRole>.none)
                        Divider()
                        ForEach(CursorRole.systemApplicableRoles, id: \.self) { role in
                            Text(role.displayName).tag(Optional(role))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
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

        return HStack(spacing: AuraSpacing.sm + 2) {
            ZStack {
                RoundedRectangle(cornerRadius: AuraRadius.xs + 2, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                if let summary {
                    Image(nsImage: summary.thumbnail)
                        .resizable()
                        .interpolation(summary.isVector ? .high : .none)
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
                            .foregroundStyle(AuraPalette.warning)
                            .help("原始热点越界，建议校准")
                    }
                }

                HStack(spacing: 5) {
                    if let role = entry.role {
                        AuraBadge(
                            text: role.shortBadgeName,
                            tint: role.isApplicableInMVP ? AuraPalette.primaryAccent : AuraPalette.neutral,
                            capsule: false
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
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)

                if let packName = entry.packName, controller.preferences.libraryViewMode == .flat {
                    Text(entry.schemeName.map { "\(packName) · \($0)" } ?? packName)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: AuraSpacing.xs)

            if isApplied {
                AuraBadge(text: "已应用", tint: AuraPalette.success, capsule: true, fontWeight: .semibold)
            }
        }
        .padding(.vertical, 3)
    }

    private var emptyLibraryView: some View {
        VStack(spacing: AuraSpacing.sm + 2) {
            Spacer()
            Image(systemName: "cursorarrow.rays")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text("光标库为空")
                .font(.headline)
            Text("拖入 .cur / .ani / .svg / .cape / .png / .gif、指针包文件夹或 .zip 即可开始")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(20)
    }

    private var emptySearchView: some View {
        VStack(spacing: AuraSpacing.sm) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(searchText.isEmpty ? "当前筛选条件下暂无光标" : "没有匹配“\(searchText)”的光标")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(20)
    }

    private var footerBar: some View {
        HStack {
            Text("共 \(library.entries.count) 个光标")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer()
            Button(action: onChooseFile) {
                Label("导入…", systemImage: "plus.circle")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(AuraPalette.primaryAccent)
        }
        .padding(.horizontal, AuraSpacing.md + 2)
        .padding(.vertical, AuraSpacing.sm + 2)
    }
}
