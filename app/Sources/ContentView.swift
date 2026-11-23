import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var controller = CursorController.shared
    @ObservedObject private var library = CursorController.shared.library
    @State private var searchText = ""

    private var filteredEntries: [LibraryEntry] {
        let ordered = Array(library.entries.reversed())
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return ordered }
        return ordered.filter { $0.fileName.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        ZStack {
            NavigationSplitView {
                sidebar
                    .navigationSplitViewColumnWidth(min: 215, ideal: 255, max: 310)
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
                .help("选择 .cur / .ani 文件导入")

                if controller.appliedItemID != nil {
                    Button {
                        controller.restore()
                    } label: {
                        Label("恢复系统光标", systemImage: "arrow.uturn.backward")
                    }
                    .help("恢复系统默认箭头")
                }
            }
        }
        .sheet(isPresented: $controller.isCalibrating) {
            if let item = controller.item {
                HotspotCalibrationView(
                    cursorID: item.id,
                    asset: item.asset,
                    initialHotspot: item.hotspot
                ) { hotspot in
                    controller.saveHotspot(hotspot)
                }
            }
        }
        .animation(.easeInOut(duration: 0.16), value: controller.isTargeted)
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.callout)
                TextField("搜索光标名称…", text: $searchText)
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
            .padding(.bottom, 8)

            if library.entries.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "cursorarrow.rays")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text("光标库为空")
                        .font(.headline)
                    Text("拖入 .cur 或 .ani 文件即可开始试玩")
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
                    ForEach(filteredEntries) { entry in
                        sidebarRow(entry)
                            .tag(entry.id)
                            .contextMenu {
                                Button("预览试玩") {
                                    controller.selectEntry(entry)
                                }
                                Button("应用到系统箭头") {
                                    controller.selectEntry(entry)
                                    controller.apply()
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

    private func sidebarRow(_ entry: LibraryEntry) -> some View {
        let summary = controller.summary(for: entry)
        let isApplied = controller.appliedItemID == entry.id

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
                    if let summary {
                        Text("\(summary.width)×\(summary.height)")
                        Text("·")
                        Text(summary.isAnimated ? "动画 \(summary.frameCount)帧" : "静态")
                    } else {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(entry.byteCount), countStyle: .file))
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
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
                Button("保留现有") {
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
                Text("把 Windows .cur / .ani 光标拖到这里")
                    .font(.title2.bold())
                Text("导入后可在 Live Cursor Playground 中安全试玩，校准热点后再应用到系统箭头。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            Button("选择 .cur / .ani 文件…") {
                chooseFile()
            }
            .auraGlassButtonStyle(prominent: true)
            .controlSize(.large)

            Text("支持一次拖入多个文件；文件夹与 ZIP 将在后续版本加入")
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(item.displayName)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)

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

                HStack(spacing: 8) {
                    Text("\(item.asset.width)×\(item.asset.height) px")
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

            HStack(spacing: 10) {
                if let ani = item.asset.aniFile {
                    aniNotices(ani)
                }

                Spacer(minLength: 8)

                AuraGlassContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        if item.needsCalibration {
                            Button("校准热点…") {
                                controller.isCalibrating = true
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: true)

                            Button("仍要应用（中心热点）") {
                                controller.apply()
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: false)
                        } else {
                            Button("校准热点…") {
                                controller.isCalibrating = true
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: false)

                            Button(controller.isCurrentItemApplied ? "重新应用" : "应用到系统箭头") {
                                controller.apply()
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .auraGlassButtonStyle(prominent: true)
                        }

                        if controller.appliedItemID != nil {
                            Button("恢复系统光标") {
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
        let appliedName = controller.appliedItemID.flatMap { library.entry(id: $0)?.fileName }
        return HStack(spacing: 6) {
            Circle()
                .fill(appliedName != nil ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 7, height: 7)
            if let appliedName {
                Text("系统箭头：\(appliedName)")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 180)
            } else {
                Text("系统箭头：默认")
            }
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .auraGlassSurface(
            style: appliedName != nil ? .tinted(.green) : .subtle,
            in: Capsule()
        )
    }

    private var globalDropOverlay: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Color.accentColor)
                Text("松开以导入 .cur / .ani 光标")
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
            UTType(filenameExtension: "ani") ?? .data
        ]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if panel.runModal() == .OK {
            controller.importFiles(panel.urls)
        }
    }
}
