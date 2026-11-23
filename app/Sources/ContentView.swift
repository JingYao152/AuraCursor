import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var controller = CursorController.shared
    @ObservedObject private var library = CursorController.shared.library

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                dropZone

                HStack {
                    Spacer()
                    Button("或选择 .cur / .ani 文件…") {
                        chooseFile()
                    }
                    .buttonStyle(.link)
                }

                if let request = controller.duplicateRequest {
                    duplicatePrompt(request)
                }

                if let item = controller.item {
                    preview(item)
                    actions(item)
                }

                if !controller.results.isEmpty {
                    results
                }

                if let error = controller.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }

                libraryList
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 560, minHeight: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $controller.isCalibrating) {
            if let item = controller.item {
                HotspotCalibrationView(
                    image: item.asset.primaryImage,
                    width: item.asset.width,
                    height: item.asset.height,
                    initialHotspot: item.hotspot
                ) { hotspot in
                    controller.saveHotspot(hotspot)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("AuraCursor")
                .font(.largeTitle.bold())
            Text("把 Windows .cur / .ani 光标拖进来，预览后应用到系统箭头。")
                .foregroundStyle(.secondary)
        }
    }

    private var dropZone: some View {
        RoundedRectangle(cornerRadius: 12)
            .strokeBorder(
                controller.isTargeted ? Color.accentColor : Color.secondary.opacity(0.5),
                style: StrokeStyle(lineWidth: 2, dash: [8, 6])
            )
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(controller.isTargeted ? Color.accentColor.opacity(0.08) : Color.clear)
            )
            .frame(height: 140)
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "cursorarrow.rays")
                        .font(.system(size: 28))
                        .foregroundStyle(controller.isTargeted ? Color.accentColor : Color.secondary)
                    Text(controller.item == nil ? "把 .cur / .ani 文件拖到这里" : "拖入更多 .cur / .ani 文件")
                        .font(.headline)
                    Text("支持一次拖入多个文件；文件夹和 ZIP 后续加入")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .onDrop(of: [UTType.fileURL], isTargeted: $controller.isTargeted) { providers in
                controller.handleDrop(providers: providers)
            }
    }

    private func duplicatePrompt(_ request: DuplicateRequest) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("已存在相同内容", systemImage: "doc.on.doc")
                .font(.callout.bold())
            Text("“\(request.sourceURL.lastPathComponent)”与库中的“\(request.existing.fileName)”内容相同。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("保留现有") {
                    controller.keepExistingDuplicate()
                }
                Button("导入副本") {
                    controller.importDuplicateCopy()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func preview(_ item: ImportedCursor) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Group {
                if let ani = item.asset.aniFile {
                    AnimatedCursorPreview(
                        frames: ani.frames.map(\.image),
                        delays: item.asset.frameDelays,
                        width: item.asset.width,
                        height: item.asset.height
                    )
                } else {
                    Image(nsImage: NSImage(
                        cgImage: item.asset.primaryImage,
                        size: NSSize(width: item.asset.width, height: item.asset.height)
                    ))
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                }
            }
            .frame(width: 128, height: 128)
            .padding(8)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.3))
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(item.displayName)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let file = item.asset.curFile {
                    Text("\(file.primary.width) × \(file.primary.height) px · \(file.primary.bitsPerPixel) bpp")
                } else {
                    Text("\(item.asset.width) × \(item.asset.height) px · 动画")
                }
                Text("热点 (\(Int(item.hotspot.x)), \(Int(item.hotspot.y)))")
                if let ani = item.asset.aniFile {
                    Text(
                        "\(ani.frameCount) 帧 · 每帧 " +
                        ani.frames.map { "\(Int(($0.delay * 1000).rounded()))" }.joined(separator: "/") +
                        " ms · 总时长 \(String(format: "%.2f", ani.totalDuration)) s"
                    )
                    if ani.sequence != Array(0..<ani.frameCount) {
                        Text("播放序列：" + ani.sequence.map(String.init).joined(separator: " → "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if ani.usesFallbackRate {
                        Text("文件未带有效速率，按 100 ms/帧播放")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else if ani.usesDefaultRate {
                        Text("使用 anih 默认速率")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if ani.hotspotsDiffer {
                        Text("各帧热点不一致，已统一使用第一帧热点")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if ani.hasMixedSizes {
                        Text("各帧尺寸不一致，已按最大帧尺寸对齐")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                if let file = item.asset.curFile, file.images.count > 1 {
                    Text("含 \(file.images.count) 个尺寸，已选最大 \(file.primary.width) × \(file.primary.height)")
                    Text("尺寸：" + file.images
                        .map { "\($0.width)×\($0.height)" }
                        .joined(separator: "、"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("文件大小 \(ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file))")

                if item.needsCalibration {
                    Label("热点越界，暂用图像中心，建议校准", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                } else {
                    Label("热点在图像范围内", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }

                if controller.isCurrentItemApplied {
                    Label("已应用到系统箭头", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                }
            }
            .font(.callout)
            Spacer()
        }
    }

    private func actions(_ item: ImportedCursor) -> some View {
        HStack(spacing: 12) {
            if item.needsCalibration {
                Button("校准热点…") {
                    controller.isCalibrating = true
                }
                .buttonStyle(.borderedProminent)
                Button("仍要应用（使用中心热点）") {
                    controller.apply()
                }
            } else {
                Button("应用到系统箭头") {
                    controller.apply()
                }
                .buttonStyle(.borderedProminent)
                Button("校准热点…") {
                    controller.isCalibrating = true
                }
            }

            if controller.appliedItemID != nil {
                Button("恢复系统光标") {
                    controller.restore()
                }
            }

            Spacer()

            if controller.appliedItemID != nil && !controller.isCurrentItemApplied {
                Text("系统当前已应用另一个预览")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(controller.results) { result in
                Label(
                    "\(result.fileName)：\(result.message)",
                    systemImage: result.isError ? "xmark.octagon.fill" : "checkmark.circle.fill"
                )
                .foregroundStyle(result.isError ? Color.red : Color.secondary)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var libraryList: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !library.entries.isEmpty {
                Text("导入库")
                    .font(.headline)
                ForEach(Array(library.entries.reversed())) { entry in
                    Button {
                        controller.selectEntry(entry)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "cursorarrow")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.fileName)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text(
                                    entry.importedAt,
                                    format: .dateTime.month().day().hour().minute()
                                )
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                            if controller.item?.id == entry.id {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                            }
                            Spacer()
                            Text(ByteCountFormatter.string(
                                fromByteCount: Int64(entry.byteCount),
                                countStyle: .file
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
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

private struct AnimatedCursorPreview: View {
    let frames: [CGImage]
    let delays: [TimeInterval]
    let width: Int
    let height: Int

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            Image(nsImage: NSImage(
                cgImage: frames[frameIndex(at: context.date.timeIntervalSinceReferenceDate)],
                size: NSSize(width: width, height: height)
            ))
            .resizable()
            .interpolation(.none)
            .scaledToFit()
        }
    }

    private func frameIndex(at time: TimeInterval) -> Int {
        guard frames.count > 1, delays.count == frames.count else { return 0 }
        let total = delays.reduce(0, +)
        guard total > 0 else { return 0 }
        var remaining = time.truncatingRemainder(dividingBy: total)
        if remaining < 0 { remaining += total }
        for (index, delay) in delays.enumerated() {
            if remaining < delay { return index }
            remaining -= delay
        }
        return frames.count - 1
    }
}
