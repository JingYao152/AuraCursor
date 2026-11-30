import Foundation

extension CursorController {
    func importXcursorThemeFolderIntoBatch(_ folderURL: URL) {
        activeBatchSourceBadge = "来自 Xcursor"
        do {
            let outcome = try XcursorThemeImporter.importTheme(from: folderURL)
            activeBatchTitle = outcome.themeName

            let commitItems = outcome.cursors.map { item in
                PackEntryCommitItem(
                    role: item.role,
                    fileName: item.fileName,
                    data: item.data,
                    hash: CursorLibrary.hash(item.data)
                )
            }

            let summary = try library.addPackEntries(
                packName: outcome.themeName,
                schemeName: "Xcursor",
                items: commitItems
            )

            for entry in summary.addedEntries {
                if let imported = try? makeImportedCursor(entry: entry) {
                    cacheSummary(for: entry, asset: imported.asset, needsCalibration: imported.needsCalibration)
                }
                let roleText = entry.role?.displayName ?? "未关联角色"
                let applyNote = entry.role.map {
                    $0.isSystemApplicable ? "可\($0.applyActionTitle)" : "已保存（macOS 无对应系统光标）"
                } ?? "默认可应用到系统箭头"
                activeBatchItems.append(ImportReportItem(
                    kind: .imported,
                    displayTarget: "\(roleText)（\(entry.fileName)）",
                    message: applyNote
                ))
                activeBatchSuccessCount += 1
                activeBatchAddedEntries.append(entry)
                updatePreferredSelection(with: entry)
            }

            for kept in summary.keptEntries {
                let target = kept.role.map { "\($0.displayName)（\(kept.entry.fileName)）" } ?? kept.entry.fileName
                activeBatchItems.append(ImportReportItem(
                    kind: .keptExisting,
                    displayTarget: target,
                    message: "已保留现有条目与校准"
                ))
                activeBatchKeptCount += 1
                updatePreferredSelection(with: kept.entry)
            }

            for skipped in outcome.skipped {
                activeBatchItems.append(ImportReportItem(
                    kind: .skipped,
                    displayTarget: skipped.name,
                    message: skipped.reason
                ))
                activeBatchSkippedOrFailedCount += 1
            }

            diagnosticLogger.log(
                kind: .importResult,
                sourceKind: "xcursor",
                status: outcome.skipped.isEmpty ? "ok" : "partial",
                count: summary.addedEntries.count + summary.keptEntries.count,
                detail: outcome.themeName
            )
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            activeBatchTitle = folderURL.lastPathComponent
            activeBatchItems.append(ImportReportItem(
                kind: .failed,
                displayTarget: folderURL.lastPathComponent,
                message: reason
            ))
            activeBatchSkippedOrFailedCount += 1
            diagnosticLogger.log(
                kind: .importResult,
                sourceKind: "xcursor",
                status: "failed",
                count: 0,
                detail: reason
            )
        }
    }

    func convertSingleXcursorIfApplicable(data: Data, sourceURL: URL) throws -> (data: Data, virtualURL: URL, note: String)? {
        if XcursorParser.looksLikeXcursor(data) {
            let name = sourceURL.lastPathComponent
            let role = XcursorRoleMapper.role(forXcursorName: name)
            let converted = try XcursorParser.parseAndConvert(data, sourceName: name, role: role)
            let virtualURL = sourceURL.deletingLastPathComponent().appendingPathComponent(converted.fileName)
            return (converted.data, virtualURL, "已从 Xcursor 转换")
        }
        if MediaCursorConverter.isSupportedExtension(sourceURL.pathExtension) {
            let baseName = sourceURL.deletingPathExtension().lastPathComponent
            let converted = try MediaCursorConverter.convert(data, baseName: baseName)
            let virtualURL = sourceURL.deletingLastPathComponent().appendingPathComponent(converted.fileName)
            return (converted.data, virtualURL, converted.sourceNote)
        }
        return nil
    }
}
