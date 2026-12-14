import CoreFoundation
import Foundation

public struct InfRoleReference: Equatable, Sendable {
    public let role: CursorRole
    public let rawReference: String
    public let relativePath: String

    public init(role: CursorRole, rawReference: String, relativePath: String) {
        self.role = role
        self.rawReference = rawReference
        self.relativePath = relativePath
    }
}

public struct InfScheme: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let references: [InfRoleReference]
    public let warnings: [String]

    public init(id: String, name: String, references: [InfRoleReference], warnings: [String]) {
        self.id = id
        self.name = name
        self.references = references
        self.warnings = warnings
    }
}

public struct InfParseResult: Equatable, Sendable {
    public let schemes: [InfScheme]
    public let encodingName: String
    public let warnings: [String]

    public init(schemes: [InfScheme], encodingName: String, warnings: [String]) {
        self.schemes = schemes
        self.encodingName = encodingName
        self.warnings = warnings
    }
}

public enum InfParserError: Error, LocalizedError, Equatable {
    case fileTooLarge(Int)
    case emptyContent
    case noValidSchemes

    public var errorDescription: String? {
        switch self {
        case .fileTooLarge(let bytes):
            return AuraLocalizationContext.localized(
                zhHans: "Install.inf 文件过大（\(bytes) 字节），超过 1 MB 安全上限",
                en: "Install.inf file is too large (\(bytes) bytes), exceeding the 1 MB safety limit"
            )
        case .emptyContent:
            return AuraLocalizationContext.localized(
                zhHans: "Install.inf 内容为空，无法解析指针方案",
                en: "Install.inf is empty and cannot be parsed into a cursor scheme"
            )
        case .noValidSchemes:
            return AuraLocalizationContext.localized(
                zhHans: "无法从 Install.inf 中识别出有效的指针方案或角色文件映射",
                en: "No valid cursor scheme or role mappings could be identified in Install.inf"
            )
        }
    }
}

public enum InfParser {
    public static let maxFileSize = 1_048_576 // 1 MB

    public static func parse(_ data: Data, fallbackSchemeName: String? = nil) throws -> InfParseResult {
        guard data.count <= maxFileSize else {
            throw InfParserError.fileTooLarge(data.count)
        }
        guard !data.isEmpty else {
            throw InfParserError.emptyContent
        }

        let resolvedFallback = fallbackSchemeName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveFallbackName = (resolvedFallback?.isEmpty == false)
            ? resolvedFallback!
            : AuraLocalizationContext.localized(zhHans: "未命名方案", en: "Untitled Scheme")

        let decoded = decodeText(data)
        let lines = decoded.text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        var sections: [String: [String]] = [:]
        var sectionOrder: [String] = []
        var currentSection: String?
        var globalWarnings: [String] = []
        if decoded.usedFallback {
            globalWarnings.append(
                AuraLocalizationContext.localized(
                    zhHans: "Install.inf 编码不明确，已按 \(decoded.encodingName) 回退解析，如名称乱码可忽略。",
                    en: "Install.inf encoding was ambiguous; parsed using \(decoded.encodingName) fallback. Ignore any garbled display names."
                )
            )
        }

        var ignoredCommandSections: Set<String> = []

        for rawLine in lines {
            let line = stripComment(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if line.hasPrefix("[") && line.hasSuffix("]") {
                let name = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
                let key = name.lowercased()
                currentSection = key
                if sections[key] == nil {
                    sections[key] = []
                    sectionOrder.append(key)
                }
                if isPotentiallyActiveSection(key) {
                    ignoredCommandSections.insert(name)
                }
                continue
            }

            if let section = currentSection {
                sections[section, default: []].append(line)
            }
        }

        if !ignoredCommandSections.isEmpty {
            let separator = AuraLocalizationContext.localized(zhHans: "、", en: ", ")
            let list = ignoredCommandSections.sorted().joined(separator: separator)
            globalWarnings.append(
                AuraLocalizationContext.localized(
                    zhHans: "已安全忽略非指针映射段（\(list)），未执行任何安装或注册表操作。",
                    en: "Safely ignored non-cursor sections (\(list)); no installation or registry operations were executed."
                )
            )
        }

        let strings = parseStrings(sections["strings"] ?? [])
        let curDirValue = strings["cur_dir"] ?? strings["cursor_dir"] ?? strings["curdir"]

        var schemes: [InfScheme] = []
        var seenSchemeIDs: Set<String> = []

        for sectionKey in sectionOrder {
            guard sectionKey != "strings" && sectionKey != "version" else { continue }
            for line in sections[sectionKey] ?? [] {
                guard let parsed = parseSchemeRegistryLine(
                    line,
                    strings: strings,
                    curDirValue: curDirValue,
                    fallbackName: effectiveFallbackName,
                    index: schemes.count
                ) else { continue }

                if seenSchemeIDs.insert(parsed.id).inserted {
                    schemes.append(parsed)
                }
            }
        }

        // 若无标准 Schemes 注册表行，尝试保守地从 [Strings] 中按常见角色键名回退
        if schemes.isEmpty {
            if let fallbackScheme = parseFallbackSchemeFromStrings(
                strings: strings,
                curDirValue: curDirValue,
                fallbackName: effectiveFallbackName
            ) {
                schemes.append(fallbackScheme)
            }
        }

        guard !schemes.isEmpty else {
            throw InfParserError.noValidSchemes
        }

        return InfParseResult(
            schemes: schemes,
            encodingName: decoded.encodingName,
            warnings: globalWarnings
        )
    }

    // MARK: - Encoding Detection

    private static func decodeText(_ data: Data) -> (text: String, encodingName: String, usedFallback: Bool) {
        let bytes = [UInt8](data)

        if bytes.count >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF {
            let body = Data(bytes.dropFirst(3))
            if let text = String(data: body, encoding: .utf8) {
                return (text, "UTF-8 (BOM)", false)
            }
        }

        if bytes.count >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE {
            let body = Data(bytes.dropFirst(2))
            if let text = String(data: body, encoding: .utf16LittleEndian) {
                return (text, "UTF-16LE (BOM)", false)
            }
        }

        if bytes.count >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF {
            let body = Data(bytes.dropFirst(2))
            if let text = String(data: body, encoding: .utf16BigEndian) {
                return (text, "UTF-16BE (BOM)", false)
            }
        }

        // 无 BOM 的 UTF-16LE 启发式检测
        if bytes.count >= 4 && bytes.count.isMultiple(of: 2) {
            let sampleCount = min(bytes.count, 512)
            var evenNuls = 0
            var oddNuls = 0
            let pairs = sampleCount / 2
            for index in 0..<pairs {
                if bytes[index * 2] == 0 { evenNuls += 1 }
                if bytes[index * 2 + 1] == 0 { oddNuls += 1 }
            }
            if Double(oddNuls) / Double(pairs) >= 0.30 && Double(evenNuls) / Double(pairs) < 0.10 {
                if let text = String(data: data, encoding: .utf16LittleEndian) {
                    return (text, "UTF-16LE", false)
                }
            }
        }

        if let utf8 = String(data: data, encoding: .utf8) {
            return (utf8, "UTF-8", false)
        }

        let gb18030Raw = CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
        let gb18030 = String.Encoding(rawValue: gb18030Raw)
        if let gbkText = String(data: data, encoding: gb18030) {
            return (gbkText, "GB18030 (ANSI)", false)
        }

        if let cp1252 = String(data: data, encoding: .windowsCP1252) {
            return (cp1252, "Windows-1252 (ANSI)", false)
        }

        let latin1 = String(data: data, encoding: .isoLatin1) ?? ""
        return (latin1, "ISO-Latin-1", true)
    }

    // MARK: - Line & Section Helpers

    private static func stripComment(_ line: String) -> String {
        var inQuotes = false
        var result = ""
        for char in line {
            if char == "\"" {
                inQuotes.toggle()
            } else if char == ";" && !inQuotes {
                break
            }
            result.append(char)
        }
        return result
    }

    private static func isPotentiallyActiveSection(_ lowercasedName: String) -> Bool {
        lowercasedName.contains("runonce")
            || lowercasedName.contains("command")
            || lowercasedName.contains("delfiles")
            || lowercasedName.contains("delreg")
    }

    private static func parseStrings(_ lines: [String]) -> [String: String] {
        var table: [String: String] = [:]
        for line in lines {
            guard let eqIndex = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eqIndex]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let rawValue = String(line[line.index(after: eqIndex)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }
            table[key] = unquote(rawValue)
        }
        return table
    }

    private static func unquote(_ value: String) -> String {
        var text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count >= 2 && text.hasPrefix("\"") && text.hasSuffix("\"") {
            text = String(text.dropFirst().dropLast())
        }
        return text
    }

    private static func splitCSVRespectingQuotes(_ line: String) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        for char in line {
            if char == "\"" {
                inQuotes.toggle()
                current.append(char)
            } else if char == "," && !inQuotes {
                fields.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                current = ""
            } else {
                current.append(char)
            }
        }
        fields.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
        return fields
    }

    /// 仅展开 `[Strings]` 表中明确定义的 `%Key%` 占位符，保留 `%10%`/`%24%`/`%TEMP%` 等原样
    private static func expandStrings(_ text: String, strings: [String: String]) -> String {
        var result = ""
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == "%" {
                let next = text.index(after: index)
                if let end = text[next...].firstIndex(of: "%") {
                    let token = String(text[next..<end])
                    let lowered = token.lowercased()
                    if let replacement = strings[lowered] {
                        result.append(replacement)
                    } else {
                        result.append("%\(token)%")
                    }
                    index = text.index(after: end)
                    continue
                }
            }
            result.append(text[index])
            index = text.index(after: index)
        }
        return result
    }

    private static func parseSchemeRegistryLine(
        _ line: String,
        strings: [String: String],
        curDirValue: String?,
        fallbackName: String,
        index: Int
    ) -> InfScheme? {
        let fields = splitCSVRespectingQuotes(line)
        guard fields.count >= 5 else { return nil }

        let regPath = unquote(fields[1]).lowercased()
        guard regPath.contains("control panel\\cursors\\schemes") else { return nil }

        let rawSchemeName = expandStrings(unquote(fields[2]), strings: strings)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let schemeName = isReadableName(rawSchemeName) ? rawSchemeName : "\(fallbackName) #\(index + 1)"

        // 第 5 列起是引号包裹的逗号分隔光标路径列表（兼容未加引号的多列形式）
        let rawListField = fields[4...].joined(separator: ",")
        let expandedList = expandStrings(unquote(rawListField), strings: strings)
        let rawSlots = expandedList.components(separatedBy: ",")

        var references: [InfRoleReference] = []
        var warnings: [String] = []
        if !isReadableName(rawSchemeName) {
            warnings.append(
                AuraLocalizationContext.localized(
                    zhHans: "方案名称无法解码或为空，已回退为“\(schemeName)”。",
                    en: "Scheme name was empty or unreadable; fell back to \"\(schemeName)\"."
                )
            )
        }

        for (slotIndex, rawEntry) in rawSlots.enumerated() {
            let trimmed = unquote(rawEntry).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            guard let role = CursorRole.fromSchemeSlot(slotIndex) else {
                warnings.append(
                    AuraLocalizationContext.localized(
                        zhHans: "忽略超出标准范围的槽位 #\(slotIndex + 1)：\(trimmed)",
                        en: "Ignored out-of-range scheme slot #\(slotIndex + 1): \(trimmed)"
                    )
                )
                continue
            }
            let normalized = normalizeRelativeReference(trimmed, curDirValue: curDirValue)
            references.append(InfRoleReference(
                role: role,
                rawReference: trimmed,
                relativePath: normalized
            ))
        }

        guard !references.isEmpty else { return nil }
        return InfScheme(
            id: "\(index)-\(schemeName)",
            name: schemeName,
            references: references,
            warnings: warnings
        )
    }

    private static func parseFallbackSchemeFromStrings(
        strings: [String: String],
        curDirValue: String?,
        fallbackName: String
    ) -> InfScheme? {
        var references: [InfRoleReference] = []
        for (key, value) in strings.sorted(by: { $0.key < $1.key }) {
            guard let role = CursorRole.fromStringKey(key) else { continue }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = trimmed.lowercased()
            guard lower.hasSuffix(".cur") || lower.hasSuffix(".ani") else { continue }
            let normalized = normalizeRelativeReference(trimmed, curDirValue: curDirValue)
            references.append(InfRoleReference(
                role: role,
                rawReference: trimmed,
                relativePath: normalized
            ))
        }

        guard !references.isEmpty else { return nil }
        let rawName = strings["scheme_name"] ?? strings["schemename"] ?? fallbackName
        let schemeName = isReadableName(rawName) ? rawName : fallbackName
        return InfScheme(
            id: "0-\(schemeName)",
            name: schemeName,
            references: references.sorted { $0.role.priority < $1.role.priority },
            warnings: [
                AuraLocalizationContext.localized(
                    zhHans: "未找到标准 Schemes 注册段，已从 [Strings] 角色键回退识别。",
                    en: "No standard Schemes registry section found; fell back to role keys in [Strings]."
                )
            ]
        )
    }

    /// 剥离 Windows INF 常见的虚拟安装前缀（如 `%10%\%CUR_DIR%\`、`%24%\Cursors\...`），
    /// 但保留未知环境变量（如 `%TEMP%`）、绝对路径与 `..` 给安全校验器拦截。
    private static func normalizeRelativeReference(_ raw: String, curDirValue: String?) -> String {
        var path = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/")

        let knownDirIDPrefixes = ["%10%/", "%11%/", "%24%/"]
        for prefix in knownDirIDPrefixes {
            if path.lowercased().hasPrefix(prefix) {
                path = String(path.dropFirst(prefix.count))
                break
            }
        }

        if let curDirValue, !curDirValue.isEmpty {
            let normalizedCurDir = curDirValue
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\\", with: "/")
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if !normalizedCurDir.isEmpty {
                let candidatePrefix = normalizedCurDir.lowercased() + "/"
                if path.lowercased().hasPrefix(candidatePrefix) {
                    path = String(path.dropFirst(candidatePrefix.count))
                }
            }
        }

        while path.hasPrefix("./") {
            path = String(path.dropFirst(2))
        }
        return path
    }

    private static func isReadableName(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return !trimmed.contains("\u{FFFD}")
    }
}
