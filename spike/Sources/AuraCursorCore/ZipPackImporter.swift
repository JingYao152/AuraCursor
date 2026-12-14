import Foundation

public struct ParsedZipLooseCursor: Sendable {
    public let fileName: String
    public let relativePath: String
    public let data: Data
    public let isAnimated: Bool
    public let isVector: Bool
    public let width: Int
    public let height: Int
    public let frameCount: Int
    public let needsCalibration: Bool

    public init(
        fileName: String,
        relativePath: String,
        data: Data,
        isAnimated: Bool,
        isVector: Bool = false,
        width: Int,
        height: Int,
        frameCount: Int,
        needsCalibration: Bool
    ) {
        self.fileName = fileName
        self.relativePath = relativePath
        self.data = data
        self.isAnimated = isAnimated
        self.isVector = isVector
        self.width = width
        self.height = height
        self.frameCount = frameCount
        self.needsCalibration = needsCalibration
    }
}

public struct ZipInspection: Sendable {
    public let zipURL: URL
    public let zipFileName: String
    public let packName: String
    public let temporaryDirectoryURL: URL
    public let infInspections: [FolderInspection]
    public let allCursorFileURLs: [URL]
    public let extractionSkipped: [SkippedPackItem]
    public let extractionWarnings: [String]
    public let hasNestedZip: Bool

    public func cleanup() {
        try? FileManager.default.removeItem(at: temporaryDirectoryURL)
    }
}

public struct ZipImportOutcome: Sendable {
    public let zipFileName: String
    public let packName: String
    public let schemeName: String?
    public let schemeCursors: [ParsedPackCursor]
    public let looseCursors: [ParsedZipLooseCursor]
    public let skipped: [SkippedPackItem]
    public let warnings: [String]
    public let hasNormalSelectInScheme: Bool
}

public enum ZipPackImporter {
    public static let tempDirectoryPrefix = "AuraCursor-zip-"

    public static func cleanupStaleTemporaryDirectories() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        guard let children = try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) else {
            return
        }
        for child in children where child.lastPathComponent.hasPrefix(tempDirectoryPrefix) {
            try? fm.removeItem(at: child)
        }
    }

    /// 安全解压 ZIP 到专属临时目录并自动发现其中的 Install.inf 目录与散落 .cur/.ani 文件。
    /// 若发生错误或取消，内部自动清理临时目录；若返回成功，由调用方在使用完毕后调用 `inspection.cleanup()`。
    public static func inspect(
        zipURL: URL,
        limits: ZipSecurityLimits = .default,
        shouldCancel: @Sendable () -> Bool = { false }
    ) throws -> ZipInspection {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory
            .appendingPathComponent("\(tempDirectoryPrefix)\(UUID().uuidString)", isDirectory: true)

        do {
            let extraction = try ZipArchiveReader.extract(
                zipURL: zipURL,
                to: tempDir,
                limits: limits,
                shouldCancel: shouldCancel
            )

            if shouldCancel() {
                throw CancellationError()
            }

            let infDirectories = discoverInfDirectories(in: tempDir)
            var infInspections: [FolderInspection] = []
            var warnings = extraction.warnings
            var skipped = extraction.skipped

            for infDir in infDirectories {
                if shouldCancel() { throw CancellationError() }
                do {
                    let inspection = try FolderPackImporter.inspect(folderURL: infDir)
                    infInspections.append(inspection)
                } catch {
                    let detail = (error as? LocalizedError)?.errorDescription
                        ?? AuraLocalizationContext.localized(
                            zhHans: "无法读取文件或内容损坏",
                            en: "File could not be read or is corrupted"
                        )
                    skipped.append(SkippedPackItem(
                        role: nil,
                        fileName: infDir.appendingPathComponent("Install.inf").lastPathComponent,
                        reason: AuraLocalizationContext.localized(
                            zhHans: "Install.inf 解析失败：\(detail)",
                            en: "Failed to parse Install.inf: \(detail)"
                        )
                    ))
                }
            }

            let cursorURLs = extraction.extractedFileURLs
                .filter {
                    let ext = $0.pathExtension.lowercased()
                    return ext == "cur" || ext == "ani" || ext == "svg"
                }
                .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }

            let zipFileName = zipURL.lastPathComponent
            let packName = zipURL.deletingPathExtension().lastPathComponent
            if infInspections.isEmpty && cursorURLs.isEmpty {
                try? fm.removeItem(at: tempDir)
                if extraction.hasNestedZip {
                    throw ZipPackError.onlyNestedZipFound
                }
                throw ZipPackError.noValidCursors(skipped)
            }

            // 去重警告
            var seenWarnings: Set<String> = []
            warnings = warnings.filter { seenWarnings.insert($0).inserted }

            return ZipInspection(
                zipURL: zipURL,
                zipFileName: zipFileName,
                packName: packName.isEmpty ? zipFileName : packName,
                temporaryDirectoryURL: tempDir,
                infInspections: infInspections,
                allCursorFileURLs: cursorURLs,
                extractionSkipped: skipped,
                extractionWarnings: warnings,
                hasNestedZip: extraction.hasNestedZip
            )
        } catch {
            try? fm.removeItem(at: tempDir)
            throw error
        }
    }

    /// 完成已选定方案（或无 INF 纯散文件）的 ZIP 内容解析；不会自动删除临时目录（便于多步调用，由调用方负责 `cleanup()`）。
    public static func importContents(
        from inspection: ZipInspection,
        selectedInfInspection: FolderInspection? = nil,
        selectedScheme: InfScheme? = nil,
        shouldCancel: @Sendable () -> Bool = { false }
    ) throws -> ZipImportOutcome {
        if shouldCancel() { throw CancellationError() }

        var schemeCursors: [ParsedPackCursor] = []
        var skipped = inspection.extractionSkipped
        var warnings = inspection.extractionWarnings
        var consumedCanonicalPaths: Set<String> = []
        var resolvedSchemeName: String?
        var hasNormalSelectInScheme = false

        if let folderInspection = selectedInfInspection, let scheme = selectedScheme {
            resolvedSchemeName = scheme.name
            do {
                let folderOutcome = try FolderPackImporter.importScheme(scheme, from: folderInspection)
                schemeCursors = folderOutcome.imported
                skipped.append(contentsOf: folderOutcome.skipped)
                warnings.append(contentsOf: folderOutcome.warnings)
                hasNormalSelectInScheme = folderOutcome.hasNormalSelect

                let canonicalFolder = folderInspection.folderURL.resolvingSymlinksInPath().standardizedFileURL
                for parsed in folderOutcome.imported {
                    let candidate = canonicalFolder
                        .appendingPathComponent(parsed.relativePath.replacingOccurrences(of: "\\", with: "/"))
                        .resolvingSymlinksInPath()
                        .standardizedFileURL
                        .path
                        .lowercased()
                    consumedCanonicalPaths.insert(candidate)
                }
            } catch let error as FolderPackError {
                if case .noValidCursors(let folderSkipped) = error {
                    skipped.append(contentsOf: folderSkipped)
                } else {
                    skipped.append(SkippedPackItem(
                        role: nil,
                        fileName: folderInspection.infFileName,
                        reason: error.errorDescription
                            ?? AuraLocalizationContext.localized(zhHans: "无法导入方案", en: "Failed to import scheme")
                    ))
                }
            } catch {
                let reason = (error as? LocalizedError)?.errorDescription
                    ?? AuraLocalizationContext.localized(zhHans: "无法导入方案", en: "Failed to import scheme")
                skipped.append(SkippedPackItem(
                    role: nil,
                    fileName: folderInspection.infFileName,
                    reason: reason
                ))
            }
        }

        let canonicalTempRoot = inspection.temporaryDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        let rootPrefix = canonicalTempRoot.hasSuffix("/") ? canonicalTempRoot : canonicalTempRoot + "/"

        var looseCursors: [ParsedZipLooseCursor] = []
        for fileURL in inspection.allCursorFileURLs {
            if shouldCancel() { throw CancellationError() }

            let canonicalPath = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
            if consumedCanonicalPaths.contains(canonicalPath.lowercased()) {
                continue
            }

            let relativePath: String
            if canonicalPath.hasPrefix(rootPrefix) {
                relativePath = String(canonicalPath.dropFirst(rootPrefix.count))
            } else {
                relativePath = fileURL.lastPathComponent
            }

            do {
                let data = try Data(contentsOf: fileURL)
                if fileURL.pathExtension.lowercased() == "svg" || SvgParser.looksLikeSVG(data) {
                    let svg = try SvgParser.parse(data)
                    let dims = svg.logicalDimensions()
                    looseCursors.append(ParsedZipLooseCursor(
                        fileName: fileURL.lastPathComponent,
                        relativePath: relativePath,
                        data: data,
                        isAnimated: false,
                        isVector: true,
                        width: Int(dims.width),
                        height: Int(dims.height),
                        frameCount: 1,
                        needsCalibration: false
                    ))
                } else if AniParser.looksLikeANI(data) {
                    let ani = try AniParser.parse(data)
                    looseCursors.append(ParsedZipLooseCursor(
                        fileName: fileURL.lastPathComponent,
                        relativePath: relativePath,
                        data: data,
                        isAnimated: true,
                        isVector: false,
                        width: ani.width,
                        height: ani.height,
                        frameCount: ani.frameCount,
                        needsCalibration: ani.needsCalibration
                    ))
                } else {
                    let cur = try CurParser.parse(data)
                    looseCursors.append(ParsedZipLooseCursor(
                        fileName: fileURL.lastPathComponent,
                        relativePath: relativePath,
                        data: data,
                        isAnimated: false,
                        isVector: false,
                        width: cur.primary.width,
                        height: cur.primary.height,
                        frameCount: 1,
                        needsCalibration: cur.primary.needsCalibration
                    ))
                }
            } catch {
                let detail = (error as? LocalizedError)?.errorDescription
                    ?? AuraLocalizationContext.localized(zhHans: "文件格式不受支持或已损坏", en: "Unsupported or corrupted file")
                skipped.append(SkippedPackItem(
                    role: nil,
                    fileName: fileURL.lastPathComponent,
                    reason: AuraLocalizationContext.localized(
                        zhHans: "文件解析失败：\(detail)",
                        en: "Failed to parse file: \(detail)"
                    )
                ))
            }
        }

        guard !schemeCursors.isEmpty || !looseCursors.isEmpty else {
            if inspection.hasNestedZip {
                throw ZipPackError.onlyNestedZipFound
            }
            throw ZipPackError.noValidCursors(skipped)
        }

        var seenWarnings: Set<String> = []
        warnings = warnings.filter { seenWarnings.insert($0).inserted }

        return ZipImportOutcome(
            zipFileName: inspection.zipFileName,
            packName: inspection.packName,
            schemeName: resolvedSchemeName,
            schemeCursors: schemeCursors,
            looseCursors: looseCursors,
            skipped: skipped,
            warnings: warnings,
            hasNormalSelectInScheme: hasNormalSelectInScheme
        )
    }

    // MARK: - INF Discovery

    private static func discoverInfDirectories(in rootURL: URL) -> [URL] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var infDirs: [URL] = []
        var seenPaths: Set<String> = []

        for case let url as URL in enumerator {
            guard url.lastPathComponent.lowercased() == "install.inf" else { continue }
            let dir = url.deletingLastPathComponent()
            let canonical = dir.resolvingSymlinksInPath().standardizedFileURL.path
            if seenPaths.insert(canonical).inserted {
                infDirs.append(dir)
            }
        }

        return infDirs.sorted { lhs, rhs in
            let lDepth = lhs.pathComponents.count
            let rDepth = rhs.pathComponents.count
            if lDepth != rDepth { return lDepth < rDepth }
            return lhs.path.localizedStandardCompare(rhs.path) == .orderedAscending
        }
    }
}
