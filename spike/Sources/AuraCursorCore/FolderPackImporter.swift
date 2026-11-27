import Foundation

public struct ParsedPackCursor: Sendable {
    public let role: CursorRole
    public let fileName: String
    public let relativePath: String
    public let data: Data
    public let isAnimated: Bool
    public let width: Int
    public let height: Int
    public let frameCount: Int
    public let needsCalibration: Bool

    public init(
        role: CursorRole,
        fileName: String,
        relativePath: String,
        data: Data,
        isAnimated: Bool,
        width: Int,
        height: Int,
        frameCount: Int,
        needsCalibration: Bool
    ) {
        self.role = role
        self.fileName = fileName
        self.relativePath = relativePath
        self.data = data
        self.isAnimated = isAnimated
        self.width = width
        self.height = height
        self.frameCount = frameCount
        self.needsCalibration = needsCalibration
    }
}

public struct SkippedPackItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let role: CursorRole?
    public let fileName: String
    public let reason: String

    public init(id: UUID = UUID(), role: CursorRole?, fileName: String, reason: String) {
        self.id = id
        self.role = role
        self.fileName = fileName
        self.reason = reason
    }
}

public struct FolderInspection: Sendable {
    public let folderURL: URL
    public let folderName: String
    public let infFileName: String
    public let parseResult: InfParseResult

    public var isMultiScheme: Bool {
        parseResult.schemes.count > 1
    }
}

public struct FolderImportOutcome: Sendable {
    public let packName: String
    public let schemeName: String
    public let imported: [ParsedPackCursor]
    public let skipped: [SkippedPackItem]
    public let warnings: [String]
    public let hasNormalSelect: Bool
}

public enum FolderPackError: Error, LocalizedError, Equatable {
    case notADirectory
    case missingInstallInf
    case unsafeInfFile(String)
    case infParseFailed(String)
    case noValidCursors([SkippedPackItem])

    public var errorDescription: String? {
        switch self {
        case .notADirectory:
            return "所选路径不是有效的文件夹"
        case .missingInstallInf:
            return "文件夹导入需要 Install.inf；可拖入单个文件，或把文件夹压缩为 zip（zip 内散文件可直接导入）"
        case .unsafeInfFile(let reason):
            return "Install.inf 未通过安全校验：\(reason)"
        case .infParseFailed(let reason):
            return reason
        case .noValidCursors:
            return "未能从该文件夹中解析出任何有效光标文件"
        }
    }
}

public enum FolderPackImporter {
    public static let maxRoleFilesPerScheme = 64

    public static func inspect(folderURL: URL) throws -> FolderInspection {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: folderURL.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw FolderPackError.notADirectory
        }

        let topLevelItems = try fm.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )

        guard let infURL = topLevelItems.first(where: { $0.lastPathComponent.lowercased() == "install.inf" }) else {
            throw FolderPackError.missingInstallInf
        }

        let resourceValues = try infURL.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
        if resourceValues.isSymbolicLink == true {
            throw FolderPackError.unsafeInfFile("拒绝读取符号链接形式的 Install.inf")
        }
        guard resourceValues.isRegularFile == true else {
            throw FolderPackError.unsafeInfFile("Install.inf 不是常规文件")
        }
        if let fileSize = resourceValues.fileSize, fileSize > InfParser.maxFileSize {
            throw FolderPackError.unsafeInfFile("文件超过 1 MB 安全上限")
        }

        let canonicalRoot = folderURL.resolvingSymlinksInPath().standardizedFileURL
        let canonicalInf = infURL.resolvingSymlinksInPath().standardizedFileURL
        let rootPrefix = canonicalRoot.path.hasSuffix("/") ? canonicalRoot.path : canonicalRoot.path + "/"
        guard canonicalInf.path.hasPrefix(rootPrefix) else {
            throw FolderPackError.unsafeInfFile("Install.inf 实际路径超出文件夹范围")
        }

        let data = try Data(contentsOf: infURL)
        do {
            let parseResult = try InfParser.parse(data, fallbackSchemeName: folderURL.lastPathComponent)
            return FolderInspection(
                folderURL: folderURL,
                folderName: folderURL.lastPathComponent,
                infFileName: infURL.lastPathComponent,
                parseResult: parseResult
            )
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            throw FolderPackError.infParseFailed(message)
        }
    }

    public static func importScheme(
        _ scheme: InfScheme,
        from inspection: FolderInspection
    ) throws -> FolderImportOutcome {
        let folderURL = inspection.folderURL
        let canonicalRoot = folderURL.resolvingSymlinksInPath().standardizedFileURL
        let rootPrefix = canonicalRoot.path.hasSuffix("/") ? canonicalRoot.path : canonicalRoot.path + "/"

        // 按角色优先级排序，确保同包内多角色共用同一文件时 Normal Select（arrow）优先保留
        let orderedRefs = scheme.references.sorted { $0.role.priority < $1.role.priority }

        var imported: [ParsedPackCursor] = []
        var skipped: [SkippedPackItem] = []
        var warnings = inspection.parseResult.warnings + scheme.warnings
        var seenCanonicalPaths: [String: CursorRole] = [:]

        for (index, ref) in orderedRefs.enumerated() {
            if index >= maxRoleFilesPerScheme {
                skipped.append(SkippedPackItem(
                    role: ref.role,
                    fileName: ref.relativePath,
                    reason: "超出单方案最大文件数上限（\(maxRoleFilesPerScheme)），已跳过"
                ))
                continue
            }

            let resolvedURL: URL
            do {
                resolvedURL = try resolveSafeFileURL(
                    relativePath: ref.relativePath,
                    in: folderURL,
                    rootPrefix: rootPrefix
                )
            } catch let error as PathSafetyError {
                skipped.append(SkippedPackItem(
                    role: ref.role,
                    fileName: ref.rawReference,
                    reason: error.localizedDescription
                ))
                continue
            } catch {
                skipped.append(SkippedPackItem(
                    role: ref.role,
                    fileName: ref.rawReference,
                    reason: "无法访问文件：\(error.localizedDescription)"
                ))
                continue
            }

            let canonicalPath = resolvedURL.resolvingSymlinksInPath().standardizedFileURL.path
            if let existingRole = seenCanonicalPaths[canonicalPath] {
                skipped.append(SkippedPackItem(
                    role: ref.role,
                    fileName: resolvedURL.lastPathComponent,
                    reason: "与「\(existingRole.displayName)」共用同一光标文件，已合并保留"
                ))
                continue
            }

            do {
                let data = try Data(contentsOf: resolvedURL)
                let parsed: ParsedPackCursor
                if AniParser.looksLikeANI(data) {
                    let ani = try AniParser.parse(data)
                    parsed = ParsedPackCursor(
                        role: ref.role,
                        fileName: resolvedURL.lastPathComponent,
                        relativePath: ref.relativePath,
                        data: data,
                        isAnimated: true,
                        width: ani.width,
                        height: ani.height,
                        frameCount: ani.frameCount,
                        needsCalibration: ani.needsCalibration
                    )
                } else {
                    let cur = try CurParser.parse(data)
                    parsed = ParsedPackCursor(
                        role: ref.role,
                        fileName: resolvedURL.lastPathComponent,
                        relativePath: ref.relativePath,
                        data: data,
                        isAnimated: false,
                        width: cur.primary.width,
                        height: cur.primary.height,
                        frameCount: 1,
                        needsCalibration: cur.primary.needsCalibration
                    )
                }
                seenCanonicalPaths[canonicalPath] = ref.role
                imported.append(parsed)
            } catch {
                let detail = (error as? LocalizedError)?.errorDescription ?? "\(error)"
                skipped.append(SkippedPackItem(
                    role: ref.role,
                    fileName: resolvedURL.lastPathComponent,
                    reason: "文件解析失败：\(detail)"
                ))
            }
        }

        guard !imported.isEmpty else {
            throw FolderPackError.noValidCursors(skipped)
        }

        let hasNormalSelect = imported.contains { $0.role == .arrow }
        if !hasNormalSelect {
            warnings.append("该方案中没有可应用的箭头（Normal Select），已入库其余角色供试玩与校准。")
        }

        return FolderImportOutcome(
            packName: inspection.folderName,
            schemeName: scheme.name,
            imported: imported,
            skipped: skipped,
            warnings: warnings,
            hasNormalSelect: hasNormalSelect
        )
    }

    // MARK: - Safe Path Resolution

    private enum PathSafetyError: Error, LocalizedError {
        case outOfBounds
        case missingFile

        var errorDescription: String? {
            switch self {
            case .outOfBounds:
                return "路径越界，已跳过"
            case .missingFile:
                return "文件不存在，已跳过"
            }
        }
    }

    private static func resolveSafeFileURL(
        relativePath: String,
        in rootURL: URL,
        rootPrefix: String
    ) throws -> URL {
        let trimmed = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw PathSafetyError.outOfBounds
        }

        let normalized = trimmed.replacingOccurrences(of: "\\", with: "/")
        // 拒绝绝对路径、UNC 路径、Windows 盘符路径及未展开环境变量（如 %TEMP%）
        if normalized.hasPrefix("/")
            || normalized.hasPrefix("//")
            || isWindowsDrivePath(normalized)
            || normalized.contains("%") {
            throw PathSafetyError.outOfBounds
        }

        let components = normalized.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !components.isEmpty else {
            throw PathSafetyError.outOfBounds
        }

        var currentURL = rootURL
        let fm = FileManager.default

        for component in components {
            if component.isEmpty || component == "." {
                continue
            }
            if component == ".." {
                throw PathSafetyError.outOfBounds
            }

            let children: [URL]
            do {
                children = try fm.contentsOfDirectory(
                    at: currentURL,
                    includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey],
                    options: []
                )
            } catch {
                throw PathSafetyError.missingFile
            }

            guard let matched = children.first(where: { $0.lastPathComponent.lowercased() == component.lowercased() }) else {
                throw PathSafetyError.missingFile
            }

            let values = try matched.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values.isSymbolicLink == true {
                throw PathSafetyError.outOfBounds
            }

            currentURL = matched
        }

        let finalValues = try currentURL.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey])
        if finalValues.isSymbolicLink == true {
            throw PathSafetyError.outOfBounds
        }
        guard finalValues.isRegularFile == true else {
            throw PathSafetyError.missingFile
        }

        let canonicalPath = currentURL.resolvingSymlinksInPath().standardizedFileURL.path
        guard canonicalPath.hasPrefix(rootPrefix) else {
            throw PathSafetyError.outOfBounds
        }
        return currentURL
    }

    private static func isWindowsDrivePath(_ path: String) -> Bool {
        let chars = Array(path)
        return chars.count >= 2 && chars[0].isLetter && chars[1] == ":"
    }
}
