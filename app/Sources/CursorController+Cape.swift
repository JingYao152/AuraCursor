import AppKit
import Foundation
import UniformTypeIdentifiers

extension CursorController {
    func importCapeFileIntoBatch(_ url: URL) {
        recordActiveBatchSource(.cape)
        do {
            let data = try Data(contentsOf: url)
            let fallbackName = url.deletingPathExtension().lastPathComponent
            let outcome = try CapeParser.parse(data, fallbackName: fallbackName)
            activeBatchTitle = outcome.capeName

            let commitItems = outcome.cursors.map { item in
                PackEntryCommitItem(
                    role: item.role,
                    fileName: item.fileName,
                    data: item.data,
                    hash: CursorLibrary.hash(item.data)
                )
            }

            let summary = try library.addPackEntries(
                packName: outcome.capeName,
                schemeName: outcome.author,
                items: commitItems
            )

            for entry in summary.addedEntries {
                if let imported = try? makeImportedCursor(entry: entry) {
                    cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
                }
                let roleText = entry.role?.displayName ?? AuraL10n.controller("controller.import.fallback_role.unassigned")
                let applyNote = entry.role.map {
                    $0.isSystemApplicable
                        ? AuraL10n.controller("controller.import.note.can_apply", $0.applyActionTitle)
                        : AuraL10n.controller("controller.import.note.saved_unsupported_short")
                } ?? AuraL10n.controller("controller.import.note.default_arrow")
                activeBatchItems.append(ImportReportItem(
                    kind: .imported,
                    displayTarget: AuraL10n.controller("controller.format.role_file", roleText, entry.fileName),
                    message: applyNote
                ))
                activeBatchSuccessCount += 1
                activeBatchAddedEntries.append(entry)
                updatePreferredSelection(with: entry)
            }

            for kept in summary.keptEntries {
                let target = kept.role.map {
                    AuraL10n.controller("controller.format.role_file", $0.displayName, kept.entry.fileName)
                } ?? kept.entry.fileName
                activeBatchItems.append(ImportReportItem(
                    kind: .keptExisting,
                    displayTarget: target,
                    message: AuraL10n.controller("controller.import.kept_existing")
                ))
                activeBatchKeptCount += 1
                updatePreferredSelection(with: kept.entry)
            }

            for skipped in outcome.skipped {
                activeBatchItems.append(ImportReportItem(
                    kind: .skipped,
                    displayTarget: skipped.key,
                    message: skipped.reason
                ))
                activeBatchSkippedOrFailedCount += 1
            }

            diagnosticLogger.log(
                kind: .importResult,
                sourceKind: "cape",
                status: outcome.skipped.isEmpty ? "ok" : "partial",
                count: summary.addedEntries.count + summary.keptEntries.count,
                detail: outcome.capeName
            )
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            activeBatchTitle = url.lastPathComponent
            activeBatchItems.append(ImportReportItem(
                kind: .failed,
                displayTarget: url.lastPathComponent,
                message: reason
            ))
            activeBatchSkippedOrFailedCount += 1
            diagnosticLogger.log(
                kind: .importResult,
                sourceKind: "cape",
                status: "failed",
                count: 0,
                detail: reason
            )
        }
    }

    func presentExportCapePanelForCurrentPack() {
        guard let item else { return }
        let entries: [(role: CursorRole, entry: LibraryEntry)]
        let defaultName: String

        if let packID = item.packID {
            let samePack = library.entries.filter { $0.packID == packID }
            var matched: [(role: CursorRole, entry: LibraryEntry)] = []
            for role in CursorRole.systemApplicableRoles {
                if let entry = samePack.first(where: { $0.role == role }) {
                    matched.append((role: role, entry: entry))
                }
            }
            entries = matched
            defaultName = item.packName ?? item.displayName
        } else {
            entries = library.entry(id: item.id).map { [(role: item.targetRole, entry: $0)] } ?? []
            defaultName = (item.displayName as NSString).deletingPathExtension
        }

        presentCapeSavePanel(capeName: defaultName, entries: entries)
    }

    func presentExportCapePanelForAppliedRoles() {
        let entries: [(role: CursorRole, entry: LibraryEntry)] = appliedRolesOrdered.compactMap { role in
            guard let id = appliedEntryIDsByRole[role],
                  let entry = library.entry(id: id) else { return nil }
            return (role: role, entry: entry)
        }
        guard !entries.isEmpty else {
            errorMessage = AuraL10n.controller("controller.cape.export_no_applied")
            return
        }
        presentCapeSavePanel(capeName: "AuraCursor-Applied", entries: entries)
    }

    func presentExportCapePanelForPack(packID: UUID, packName: String) {
        let samePack = library.entries.filter { $0.packID == packID }
        var matched: [(role: CursorRole, entry: LibraryEntry)] = []
        for role in CursorRole.systemApplicableRoles {
            if let entry = samePack.first(where: { $0.role == role }) {
                matched.append((role: role, entry: entry))
            }
        }
        presentCapeSavePanel(capeName: packName, entries: matched)
    }

    private func presentCapeSavePanel(capeName: String, entries: [(role: CursorRole, entry: LibraryEntry)]) {
        let inputs = buildCapeExportInputs(from: entries)
        guard !inputs.isEmpty else {
            errorMessage = AuraL10n.controller("controller.cape.export_no_valid_roles")
            return
        }

        let safeFileName = capeName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let panel = NSSavePanel()
        panel.title = AuraL10n.controller("controller.cape.save_panel.title")
        panel.message = AuraL10n.controller("controller.cape.save_panel.message")
        panel.nameFieldStringValue = "\(safeFileName).cape"
        panel.allowedContentTypes = [UTType(filenameExtension: "cape") ?? .propertyList]
        panel.canCreateDirectories = true

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        do {
            let data = try CapeExporter.export(capeName: capeName, roles: inputs)
            try data.write(to: destination, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([destination])
            errorMessage = nil
            lifecycleNotice = AuraL10n.controller("controller.cape.export_succeeded", destination.lastPathComponent)
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            errorMessage = AuraL10n.controller("controller.cape.export_failed", reason)
        }
    }

    private func buildCapeExportInputs(from entries: [(role: CursorRole, entry: LibraryEntry)]) -> [CapeExportRoleInput] {
        var result: [CapeExportRoleInput] = []
        for pair in entries {
            guard let loaded = try? makeImportedCursor(entry: pair.entry) else { continue }
            let styleImage: (CGImage, Int) -> CGImage = { img, frames in
                CursorVisualEffect.apply(loaded.visualEffect, to: img, frameCount: frames) ?? img
            }
            switch loaded.asset {
            case .cur(let file):
                let rep = file.multiScaleRepresentations()
                let images = ([rep.base.image] + rep.nativeAdditionalImages).map { styleImage($0, 1) }
                result.append(CapeExportRoleInput(
                    role: pair.role,
                    hotspot: loaded.hotspot,
                    frameCount: 1,
                    frameDuration: 0,
                    pointsWidth: rep.base.width,
                    pointsHeight: rep.base.height,
                    representations: images
                ))
            case .svg(_, _, let rendered):
                result.append(CapeExportRoleInput(
                    role: pair.role,
                    hotspot: loaded.hotspot,
                    frameCount: 1,
                    frameDuration: 0,
                    pointsWidth: Int(rendered.logicalSize.width),
                    pointsHeight: Int(rendered.logicalSize.height),
                    representations: [styleImage(rendered.image1x, 1), styleImage(rendered.image2x, 1)]
                ))
            case .ani(let file):
                if let sheet = try? file.makeSpriteSheet(speedMultiplier: loaded.animationSpeed) {
                    result.append(CapeExportRoleInput(
                        role: pair.role,
                        hotspot: loaded.hotspot,
                        frameCount: sheet.frameCount,
                        frameDuration: sheet.frameDuration,
                        pointsWidth: file.width,
                        pointsHeight: file.height,
                        representations: [styleImage(sheet.image, sheet.frameCount)]
                    ))
                }
            }
        }
        return result
    }
}
