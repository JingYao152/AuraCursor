import SwiftUI

struct LibrarySidebarView: View {
    @ObservedObject var controller: CursorController
    @ObservedObject var library: CursorLibrary
    @Environment(\.locale) private var locale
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
                    title = AuraL10n.shell("shell.sidebar.standalone_group")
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
        let _ = locale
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
            TextField(AuraL10n.shell("shell.sidebar.search_placeholder"), text: $searchText)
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
                .accessibilityLabel(AuraL10n.shell("shell.sidebar.clear_search"))
                .help(AuraL10n.shell("shell.sidebar.clear_search"))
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
            Picker(AuraL10n.shell("shell.sidebar.filter_label"), selection: Binding(
                get: { controller.preferences.libraryFilter },
                set: { controller.setLibraryFilter($0) }
            )) {
                ForEach(LibraryFilterMode.allCases, id: \.self) { mode in
                    Text(filterSegmentTitle(for: mode)).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .help(AuraL10n.shell("shell.sidebar.filter.help"))

            Button {
                let next: LibraryViewMode = controller.preferences.libraryViewMode == .groupedByPack ? .flat : .groupedByPack
                controller.setLibraryViewMode(next)
            } label: {
                Image(systemName: controller.preferences.libraryViewMode == .groupedByPack ? "folder.fill" : "list.bullet")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(AuraPalette.primaryAccent)
            .accessibilityLabel(AuraL10n.shell("shell.sidebar.view_mode.a11y"))
            .help(
                controller.preferences.libraryViewMode == .groupedByPack
                    ? AuraL10n.shell("shell.sidebar.view_mode.grouped_help")
                    : AuraL10n.shell("shell.sidebar.view_mode.flat_help")
            )
        }
        .padding(.horizontal, AuraSpacing.md)
        .padding(.bottom, AuraSpacing.xs + 2)
    }

    private func filterSegmentTitle(for mode: LibraryFilterMode) -> String {
        switch mode {
        case .all:
            return AuraL10n.shell("shell.sidebar.filter.all")
        case .applicable:
            return AuraL10n.shell("shell.sidebar.filter.applicable")
        case .needsCalibration:
            return AuraL10n.shell("shell.sidebar.filter.needs_calibration")
        }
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
                .accessibilityLabel(AuraL10n.shell("shell.sidebar.group.apply_pack.a11y", group.title))
                .help(
                    controller.healthState.canApply
                        ? AuraL10n.shell("shell.sidebar.group.apply_pack.help")
                        : (controller.healthState.noticeText ?? AuraL10n.shell("shell.status.engine_unavailable_short"))
                )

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
                .accessibilityLabel(AuraL10n.shell("shell.sidebar.group.export_cape.a11y", group.title))
                .help(AuraL10n.shell("shell.sidebar.group.export_cape.help"))
            }
        }
    }

    @ViewBuilder
    private func sidebarRowItem(_ entry: LibraryEntry) -> some View {
        sidebarRow(entry)
            .tag(entry.id)
            .contextMenu {
                Button(AuraL10n.shell("shell.sidebar.context.preview")) {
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
                Button(AuraL10n.shell("shell.menu.calibrate_hotspot")) {
                    controller.selectEntry(entry)
                    controller.isCalibrating = true
                }
                Menu(AuraL10n.shell("shell.role.assign_title")) {
                    Picker(AuraL10n.shell("shell.role.assign_title"), selection: Binding<CursorRole?>(
                        get: { entry.role },
                        set: { controller.rebindEntryRole(entryID: entry.id, to: $0) }
                    )) {
                        Text(AuraL10n.shell("shell.role.unassigned_default_arrow")).tag(Optional<CursorRole>.none)
                        Divider()
                        ForEach(CursorRole.systemApplicableRoles, id: \.self) { role in
                            Text(role.displayName).tag(Optional(role))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Divider()
                Button(AuraL10n.shell("shell.sidebar.context.remove"), role: .destructive) {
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
                            .accessibilityLabel(AuraL10n.shell("shell.sidebar.row.needs_calibration.help"))
                            .help(AuraL10n.shell("shell.sidebar.row.needs_calibration.help"))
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
                        Text(AuraL10n.shell("shell.common.dimensions", String(summary.width), String(summary.height)))
                        Text("·").accessibilityHidden(true)
                        Text(
                            summary.isVector
                                ? AuraL10n.shell("shell.sidebar.row.type_vector")
                                : (
                                    summary.isAnimated
                                        ? AuraL10n.shell("shell.sidebar.row.type_animated", summary.frameCount)
                                        : AuraL10n.shell("shell.sidebar.row.type_static")
                                )
                        )
                    } else {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(entry.byteCount), countStyle: .file))
                    }
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)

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
                AuraBadge(
                    text: AuraL10n.shell("shell.sidebar.row.applied_badge"),
                    tint: AuraPalette.success,
                    capsule: true,
                    fontWeight: .semibold
                )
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
            Text(AuraL10n.shell("shell.sidebar.empty_library.title"))
                .font(.headline)
            Text(AuraL10n.shell("shell.sidebar.empty_library.subtitle"))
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
            Text(
                searchText.isEmpty
                    ? AuraL10n.shell("shell.sidebar.empty_filter")
                    : AuraL10n.shell("shell.sidebar.empty_search", searchText)
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(20)
    }

    private var footerBar: some View {
        HStack {
            Text(
                library.entries.count == 1
                    ? AuraL10n.shell("shell.sidebar.footer.count.one", library.entries.count)
                    : AuraL10n.shell("shell.sidebar.footer.count.other", library.entries.count)
            )
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            Spacer()
            Button(action: onChooseFile) {
                Label(AuraL10n.shell("shell.sidebar.footer.import"), systemImage: "plus.circle")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(AuraPalette.primaryAccent)
        }
        .padding(.horizontal, AuraSpacing.md + 2)
        .padding(.vertical, AuraSpacing.sm + 2)
    }
}
