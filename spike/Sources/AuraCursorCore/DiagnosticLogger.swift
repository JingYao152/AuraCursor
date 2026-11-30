import Foundation

public enum DiagnosticSanitizer {
    private static let patterns: [(regex: NSRegularExpression, replacement: String)] = {
        let specs: [(String, String)] = [
            // file:// URLs (including percent-encoded non-ASCII volume/user paths; stop before whitespace or CJK punctuation/quotes)
            (#"file://[^\s"'<>“”）、，。；：\]}]+"#, "<redacted-url>"),
            // Quoted absolute paths that may contain spaces (e.g. "/Volumes/Alice Disk/pack.zip" or “/Users/alice smith/...”)
            ("“(/(?:Users|Volumes|private/var/folders|var/folders|private/tmp|tmp)/[^”]+)”", "“<redacted-path>”"),
            ("\"(/(?:Users|Volumes|private/var/folders|var/folders|private/tmp|tmp)/[^\"]+)\"", "\"<redacted-path>\""),
            ("'(/(?:Users|Volumes|private/var/folders|var/folders|private/tmp|tmp)/[^']+)'", "'<redacted-path>'"),
            // macOS temporary folder paths
            (#"/private/var/folders/[^\s"'<>“”）、，。；：\]}]+"#, "<redacted-temp>"),
            (#"/var/folders/[^\s"'<>“”）、，。；：\]}]+"#, "<redacted-temp>"),
            (#"/private/tmp/[^\s"'<>“”）、，。；：\]}]+"#, "<redacted-temp>"),
            (#"/tmp/[^\s"'<>“”）、，。；：\]}]+"#, "<redacted-temp>"),
            // User home & external volumes
            (#"/Users/[^/\s"'<>“”）、，。；：\]}]+(?:/[^\s"'<>“”）、，。；：\]}]*)*"#, "<redacted-path>"),
            (#"/Volumes/[^/\s"'<>“”）、，。；：\]}]+(?:/[^\s"'<>“”）、，。；：\]}]*)*"#, "<redacted-path>"),
            (#"~/[^\s"'<>“”）、，。；：\]}]+"#, "<redacted-path>")
        ]
        return specs.compactMap { pattern, replacement in
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
            return (regex, replacement)
        }
    }()

    /// 剥离字符串中的本机绝对路径、`file://` URL 与用户目录信息，防止泄露用户名或敏感目录结构。
    public static func sanitize(_ text: String) -> String {
        var result = text
        for (regex, replacement) in patterns {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: replacement)
        }
        return result
    }

    public static func sanitizeOptional(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        return sanitize(text)
    }

    public static func sanitizeMetadata(_ metadata: [String: String]?) -> [String: String]? {
        guard let metadata, !metadata.isEmpty else { return nil }
        var cleaned: [String: String] = [:]
        for (key, value) in metadata {
            cleaned[key] = sanitize(value)
        }
        return cleaned
    }

    /// 仅提取来源文件扩展名或类型标签，不保留目录路径。
    public static func sourceKind(for url: URL, isDirectory: Bool = false) -> String {
        if isDirectory { return "folder" }
        let ext = url.pathExtension.lowercased()
        return ext.isEmpty ? "unknown" : ext
    }
}

public enum DiagnosticEventKind: String, Codable, Sendable {
    case appLaunch = "app_launch"
    case healthCheck = "health_check"
    case importResult = "import_result"
    case cursorApply = "cursor_apply"
    case cursorRestore = "cursor_restore"
    case hotspotCalibrate = "hotspot_calibrate"
    case lifecycleEvent = "lifecycle_event"
    case crashRecovery = "crash_recovery"
    case resetAll = "reset_all"
    case diagnosticExport = "diagnostic_export"
    case error = "error"
}

public struct DiagnosticEvent: Codable, Equatable, Sendable {
    public let timestamp: String
    public let kind: DiagnosticEventKind
    public let sourceKind: String?
    public let role: String?
    public let status: String?
    public let count: Int?
    public let detail: String?
    public let metadata: [String: String]?

    public init(
        timestamp: String = ISO8601DateFormatter().string(from: Date()),
        kind: DiagnosticEventKind,
        sourceKind: String? = nil,
        role: String? = nil,
        status: String? = nil,
        count: Int? = nil,
        detail: String? = nil,
        metadata: [String: String]? = nil
    ) {
        self.timestamp = timestamp
        self.kind = kind
        self.sourceKind = DiagnosticSanitizer.sanitizeOptional(sourceKind)
        self.role = DiagnosticSanitizer.sanitizeOptional(role)
        self.status = DiagnosticSanitizer.sanitizeOptional(status)
        self.count = count
        self.detail = DiagnosticSanitizer.sanitizeOptional(detail)
        self.metadata = DiagnosticSanitizer.sanitizeMetadata(metadata)
    }
}

public struct DiagnosticBundle: Codable, Equatable, Sendable {
    public struct SystemSummary: Codable, Equatable, Sendable {
        public let osVersion: String
        public let architecture: String
        public let displaySummary: String

        public init(osVersion: String, architecture: String, displaySummary: String) {
            self.osVersion = DiagnosticSanitizer.sanitize(osVersion)
            self.architecture = DiagnosticSanitizer.sanitize(architecture)
            self.displaySummary = DiagnosticSanitizer.sanitize(displaySummary)
        }
    }

    public struct RoleCapabilitySnapshot: Codable, Equatable, Sendable {
        public let role: String
        public let key: String
        public let isReadable: Bool
        public let error: String?

        public init(role: String, key: String, isReadable: Bool, error: String? = nil) {
            self.role = role
            self.key = key
            self.isReadable = isReadable
            self.error = DiagnosticSanitizer.sanitizeOptional(error)
        }
    }

    public struct EngineSummary: Codable, Equatable, Sendable {
        public let healthStatus: String
        public let healthNotice: String?
        public let roleCapabilities: [RoleCapabilitySnapshot]

        public init(healthStatus: String, healthNotice: String?, roleCapabilities: [RoleCapabilitySnapshot]) {
            self.healthStatus = DiagnosticSanitizer.sanitize(healthStatus)
            self.healthNotice = DiagnosticSanitizer.sanitizeOptional(healthNotice)
            self.roleCapabilities = roleCapabilities
        }
    }

    public struct SessionSummary: Codable, Equatable, Sendable {
        public let appliedRoles: [String]
        public let wantsLaunchAtLogin: Bool
        public let loginItemStatus: String
        public let libraryEntryCount: Int

        public init(appliedRoles: [String], wantsLaunchAtLogin: Bool, loginItemStatus: String, libraryEntryCount: Int) {
            self.appliedRoles = appliedRoles
            self.wantsLaunchAtLogin = wantsLaunchAtLogin
            self.loginItemStatus = DiagnosticSanitizer.sanitize(loginItemStatus)
            self.libraryEntryCount = libraryEntryCount
        }
    }

    public let schemaVersion: String
    public let exportedAt: String
    public let appVersion: String
    public let buildNumber: String
    public let system: SystemSummary
    public let engine: EngineSummary
    public let session: SessionSummary
    public let recentEvents: [DiagnosticEvent]

    public init(
        schemaVersion: String = "1",
        exportedAt: String = ISO8601DateFormatter().string(from: Date()),
        appVersion: String,
        buildNumber: String,
        system: SystemSummary,
        engine: EngineSummary,
        session: SessionSummary,
        recentEvents: [DiagnosticEvent]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.system = system
        self.engine = engine
        self.session = session
        self.recentEvents = recentEvents
    }
}

public final class DiagnosticLogger: @unchecked Sendable {
    public let logsDirectory: URL
    public let currentLogURL: URL
    public let archiveLogURL: URL
    public let maxFileBytes: Int

    private let queue = DispatchQueue(label: "com.auracursor.diagnostic-logger", qos: .utility)

    public init(logsDirectory: URL? = nil, maxFileBytes: Int = 2 * 1024 * 1024) {
        let dir = logsDirectory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AuraCursor", isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
        self.logsDirectory = dir
        self.currentLogURL = dir.appendingPathComponent("events.jsonl", isDirectory: false)
        self.archiveLogURL = dir.appendingPathComponent("events.1.jsonl", isDirectory: false)
        self.maxFileBytes = max(1024, maxFileBytes)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    public func log(
        kind: DiagnosticEventKind,
        sourceKind: String? = nil,
        role: String? = nil,
        status: String? = nil,
        count: Int? = nil,
        detail: String? = nil,
        metadata: [String: String]? = nil
    ) {
        let event = DiagnosticEvent(
            kind: kind,
            sourceKind: sourceKind,
            role: role,
            status: status,
            count: count,
            detail: detail,
            metadata: metadata
        )
        queue.sync {
            appendLocked(event)
        }
    }

    public func recentEvents(limit: Int = 500) -> [DiagnosticEvent] {
        queue.sync {
            var all: [DiagnosticEvent] = []
            for fileURL in [archiveLogURL, currentLogURL] {
                guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { continue }
                for line in content.split(whereSeparator: \.isNewline) {
                    guard let data = line.data(using: .utf8),
                          let decoded = try? JSONDecoder().decode(DiagnosticEvent.self, from: data) else {
                        continue
                    }
                    all.append(decoded)
                }
            }
            if all.count > limit {
                return Array(all.suffix(limit))
            }
            return all
        }
    }

    public func encodeBundle(_ bundle: DiagnosticBundle) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(bundle)
    }

    public func clearLogs() {
        queue.sync {
            try? FileManager.default.removeItem(at: currentLogURL)
            try? FileManager.default.removeItem(at: archiveLogURL)
        }
    }

    private func appendLocked(_ event: DiagnosticEvent) {
        let fm = FileManager.default
        try? fm.createDirectory(at: logsDirectory, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard var lineData = try? encoder.encode(event) else { return }
        lineData.append(0x0A) // '\n'

        if let attrs = try? fm.attributesOfItem(atPath: currentLogURL.path),
           let fileSize = attrs[.size] as? Int,
           fileSize + lineData.count > maxFileBytes {
            try? fm.removeItem(at: archiveLogURL)
            try? fm.moveItem(at: currentLogURL, to: archiveLogURL)
        }

        if fm.fileExists(atPath: currentLogURL.path),
           let handle = try? FileHandle(forWritingTo: currentLogURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: lineData)
        } else {
            try? lineData.write(to: currentLogURL, options: .atomic)
        }
    }
}
