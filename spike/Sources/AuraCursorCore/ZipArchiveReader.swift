import Compression
import Foundation

public struct ZipSecurityLimits: Sendable {
    public let maxEntryCount: Int
    public let maxTotalUncompressedBytes: Int
    public let maxSingleFileBytes: Int
    public let maxInfFileBytes: Int
    public let maxCompressionRatio: Double
    public let zipBombMinBytesForRatioCheck: Int

    public static let `default` = ZipSecurityLimits(
        maxEntryCount: 200,
        maxTotalUncompressedBytes: 100 * 1024 * 1024,
        maxSingleFileBytes: 10 * 1024 * 1024,
        maxInfFileBytes: InfParser.maxFileSize,
        maxCompressionRatio: 100.0,
        zipBombMinBytesForRatioCheck: 1 * 1024 * 1024
    )

    public init(
        maxEntryCount: Int = 200,
        maxTotalUncompressedBytes: Int = 100 * 1024 * 1024,
        maxSingleFileBytes: Int = 10 * 1024 * 1024,
        maxInfFileBytes: Int = InfParser.maxFileSize,
        maxCompressionRatio: Double = 100.0,
        zipBombMinBytesForRatioCheck: Int = 1 * 1024 * 1024
    ) {
        self.maxEntryCount = maxEntryCount
        self.maxTotalUncompressedBytes = maxTotalUncompressedBytes
        self.maxSingleFileBytes = maxSingleFileBytes
        self.maxInfFileBytes = maxInfFileBytes
        self.maxCompressionRatio = maxCompressionRatio
        self.zipBombMinBytesForRatioCheck = zipBombMinBytesForRatioCheck
    }
}

public enum ZipPackError: Error, LocalizedError, Equatable {
    case unreadableArchive(String)
    case corruptedArchive(String)
    case encryptedArchive
    case tooManyEntries(limit: Int)
    case totalSizeExceeded(limitBytes: Int)
    case suspiciousCompressionRatio
    case onlyNestedZipFound
    case noValidCursors([SkippedPackItem])

    public var errorDescription: String? {
        switch self {
        case .unreadableArchive(let detail):
            return AuraLocalizationContext.localized(
                zhHans: "无法读取 ZIP 压缩包：\(detail)",
                en: "Unable to read ZIP archive: \(detail)"
            )
        case .corruptedArchive(let detail):
            return AuraLocalizationContext.localized(
                zhHans: "ZIP 压缩包结构损坏或格式不受支持：\(detail)",
                en: "ZIP archive is corrupted or uses an unsupported format: \(detail)"
            )
        case .encryptedArchive:
            return AuraLocalizationContext.localized(
                zhHans: "MVP 不支持加密 zip，请解压后拖入文件夹或单个文件",
                en: "Encrypted ZIP archives are not supported; extract it first and drop the folder or individual files"
            )
        case .tooManyEntries(let limit):
            return AuraLocalizationContext.localized(
                zhHans: "ZIP 内文件数量超过安全上限（最多 \(limit) 个），已中止解压并清理临时文件",
                en: "ZIP contains more files than the safety limit (maximum \(limit)); extraction aborted and temporary files cleaned up"
            )
        case .totalSizeExceeded(let limitBytes):
            let mb = max(1, limitBytes / (1024 * 1024))
            return AuraLocalizationContext.localized(
                zhHans: "ZIP 解压总大小超过安全上限（\(mb) MB），已中止解压并清理临时文件",
                en: "Total uncompressed ZIP size exceeds the safety limit (\(mb) MB); extraction aborted and temporary files cleaned up"
            )
        case .suspiciousCompressionRatio:
            return AuraLocalizationContext.localized(
                zhHans: "检测到异常高压缩比（疑似 Zip Bomb），已中止解压并清理临时文件",
                en: "Abnormal compression ratio detected (possible zip bomb); extraction aborted and temporary files cleaned up"
            )
        case .onlyNestedZipFound:
            return AuraLocalizationContext.localized(
                zhHans: "压缩包内仅包含嵌套 zip（MVP 不递归解压嵌套 zip），请先解压后拖入内层压缩包或文件夹",
                en: "Archive contains only nested ZIP files (nested archives are not recursively extracted); extract it first and drop the inner archive or folder"
            )
        case .noValidCursors:
            return AuraLocalizationContext.localized(
                zhHans: "未能从该 ZIP 压缩包中解析出任何有效光标文件",
                en: "No valid cursor files could be parsed from this ZIP archive"
            )
        }
    }
}

public struct ZipExtractionResult: Sendable {
    public let extractedFileURLs: [URL]
    public let skipped: [SkippedPackItem]
    public let warnings: [String]
    public let hasNestedZip: Bool
    public let totalExtractedBytes: Int
}

public enum ZipArchiveReader {
    private static let eocdSignature: UInt32 = 0x06054b50
    private static let cdSignature: UInt32 = 0x02014b50
    private static let localHeaderSignature: UInt32 = 0x04034b50
    private static let streamChunkSize = 64 * 1024

    public static func extract(
        zipURL: URL,
        to destinationDirectory: URL,
        limits: ZipSecurityLimits = .default,
        shouldCancel: @Sendable () -> Bool = { false }
    ) throws -> ZipExtractionResult {
        if shouldCancel() { throw CancellationError() }

        let archiveData: Data
        do {
            archiveData = try Data(contentsOf: zipURL, options: .mappedIfSafe)
        } catch {
            throw ZipPackError.unreadableArchive(
                AuraLocalizationContext.localized(
                    zhHans: "文件不存在、无读取权限或内容损坏",
                    en: "File does not exist, lacks read permission, or is corrupted"
                )
            )
        }

        let entries = try parseCentralDirectory(from: archiveData)

        let fm = FileManager.default
        try fm.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        let canonicalDest = destinationDirectory.resolvingSymlinksInPath().standardizedFileURL
        let destPrefix = canonicalDest.path.hasSuffix("/") ? canonicalDest.path : canonicalDest.path + "/"

        var extractedFiles: [URL] = []
        var skipped: [SkippedPackItem] = []
        var warnings: [String] = []
        var hasNestedZip = false
        var validFileCount = 0
        var totalExtractedBytes = 0
        var fallbackCounter = 0

        for entry in entries {
            if shouldCancel() { throw CancellationError() }

            if entry.isEncrypted {
                throw ZipPackError.encryptedArchive
            }

            let decoded = decodeFileName(entry.rawNameBytes, isUTF8: entry.isUTF8Flag, fallbackIndex: &fallbackCounter)
            if let encodingWarning = decoded.warning {
                warnings.append(encodingWarning)
            }

            let rawPath = decoded.name
            let normalizedPath = rawPath.replacingOccurrences(of: "\\", with: "/")

            if shouldIgnoreMetadataPath(normalizedPath) {
                continue
            }

            if entry.isDirectory || normalizedPath.hasSuffix("/") {
                continue
            }

            if entry.isSymlink {
                skipped.append(SkippedPackItem(
                    role: nil,
                    fileName: displayName(from: normalizedPath),
                    reason: AuraLocalizationContext.localized(
                        zhHans: "符号链接条目存在安全风险，已跳过",
                        en: "Symbolic link entry poses a security risk; skipped"
                    )
                ))
                continue
            }

            guard let safeRelativeComponents = validateSafeRelativePath(normalizedPath) else {
                skipped.append(SkippedPackItem(
                    role: nil,
                    fileName: displayName(from: normalizedPath),
                    reason: AuraLocalizationContext.localized(
                        zhHans: "路径越界，已跳过",
                        en: "Path escapes archive boundary; skipped"
                    )
                ))
                continue
            }

            let fileName = safeRelativeComponents.last ?? "unknown"
            let ext = (fileName as NSString).pathExtension.lowercased()

            if ext == "zip" {
                hasNestedZip = true
                skipped.append(SkippedPackItem(
                    role: nil,
                    fileName: fileName,
                    reason: AuraLocalizationContext.localized(
                        zhHans: "不支持嵌套 zip，已跳过",
                        en: "Nested ZIP archives are not supported; skipped"
                    )
                ))
                continue
            }

            validFileCount += 1
            if validFileCount > limits.maxEntryCount {
                throw ZipPackError.tooManyEntries(limit: limits.maxEntryCount)
            }

            guard entry.compressionMethod == 0 || entry.compressionMethod == 8 else {
                skipped.append(SkippedPackItem(
                    role: nil,
                    fileName: fileName,
                    reason: AuraLocalizationContext.localized(
                        zhHans: "不支持的压缩算法（方法 \(entry.compressionMethod)），已跳过",
                        en: "Unsupported compression method (\(entry.compressionMethod)); skipped"
                    )
                ))
                continue
            }

            let singleLimit = fileName.lowercased() == "install.inf" ? limits.maxInfFileBytes : limits.maxSingleFileBytes
            if entry.uncompressedSize > singleLimit {
                let limitLabel = fileName.lowercased() == "install.inf" ? "1 MB" : "\(max(1, singleLimit / (1024 * 1024))) MB"
                skipped.append(SkippedPackItem(
                    role: nil,
                    fileName: fileName,
                    reason: AuraLocalizationContext.localized(
                        zhHans: "单文件超过安全上限（\(limitLabel)），已跳过",
                        en: "Single file exceeds safety limit (\(limitLabel)); skipped"
                    )
                ))
                continue
            }

            if totalExtractedBytes + entry.uncompressedSize > limits.maxTotalUncompressedBytes {
                throw ZipPackError.totalSizeExceeded(limitBytes: limits.maxTotalUncompressedBytes)
            }

            let compressedRange = try resolveCompressedDataRange(for: entry, in: archiveData)

            var targetURL = canonicalDest
            for component in safeRelativeComponents {
                targetURL.appendPathComponent(component, isDirectory: false)
            }
            let parentURL = targetURL.deletingLastPathComponent()
            try fm.createDirectory(at: parentURL, withIntermediateDirectories: true)

            let canonicalParent = parentURL.resolvingSymlinksInPath().standardizedFileURL
            guard canonicalParent.path == canonicalDest.path || canonicalParent.path.hasPrefix(destPrefix) else {
                skipped.append(SkippedPackItem(
                    role: nil,
                    fileName: fileName,
                    reason: AuraLocalizationContext.localized(
                        zhHans: "路径越界，已跳过",
                        en: "Path escapes archive boundary; skipped"
                    )
                ))
                continue
            }

            let writtenBytes = try extractEntryData(
                archiveData: archiveData,
                compressedRange: compressedRange,
                compressionMethod: entry.compressionMethod,
                to: targetURL,
                singleFileLimit: singleLimit,
                remainingTotalBudget: limits.maxTotalUncompressedBytes - totalExtractedBytes,
                limits: limits,
                shouldCancel: shouldCancel
            )

            totalExtractedBytes += writtenBytes
            extractedFiles.append(targetURL)
        }

        return ZipExtractionResult(
            extractedFileURLs: extractedFiles,
            skipped: skipped,
            warnings: warnings,
            hasNestedZip: hasNestedZip,
            totalExtractedBytes: totalExtractedBytes
        )
    }

    // MARK: - Central Directory Parsing

    private struct CentralDirectoryEntry {
        let versionMadeBy: UInt16
        let generalPurposeFlag: UInt16
        let compressionMethod: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let externalFileAttributes: UInt32
        let localHeaderOffset: Int
        let rawNameBytes: Data

        var isEncrypted: Bool {
            (generalPurposeFlag & 0x0001) != 0 || compressionMethod == 99
        }

        var isUTF8Flag: Bool {
            (generalPurposeFlag & 0x0800) != 0
        }

        var isUnixAttributes: Bool {
            (versionMadeBy >> 8) == 3
        }

        var unixFileType: UInt32 {
            (externalFileAttributes >> 16) & 0o170000
        }

        var isSymlink: Bool {
            isUnixAttributes && unixFileType == 0o120000
        }

        var isDirectory: Bool {
            isUnixAttributes && unixFileType == 0o040000
        }
    }

    private static func parseCentralDirectory(from data: Data) throws -> [CentralDirectoryEntry] {
        guard data.count >= 22 else {
            throw ZipPackError.corruptedArchive(
                AuraLocalizationContext.localized(
                    zhHans: "文件过小，不是有效的 ZIP 压缩包",
                    en: "File is too small to be a valid ZIP archive"
                )
            )
        }

        let maxSearchLength = min(data.count, 65535 + 22)
        let searchStart = data.count - maxSearchLength
        var eocdOffset: Int?

        var cursor = data.count - 22
        while cursor >= searchStart {
            if readUInt32LE(data, at: cursor) == eocdSignature {
                let commentLength = Int(readUInt16LE(data, at: cursor + 20))
                if cursor + 22 + commentLength == data.count {
                    eocdOffset = cursor
                    break
                }
            }
            cursor -= 1
        }

        guard let eocd = eocdOffset else {
            throw ZipPackError.corruptedArchive(
                AuraLocalizationContext.localized(
                    zhHans: "未找到 ZIP 结束目录记录（EOCD）",
                    en: "ZIP End of Central Directory (EOCD) record not found"
                )
            )
        }

        let totalEntries = Int(readUInt16LE(data, at: eocd + 10))
        let cdSize = Int(readUInt32LE(data, at: eocd + 12))
        let cdOffset = Int(readUInt32LE(data, at: eocd + 16))

        if totalEntries == 0xFFFF || cdSize == 0xFFFFFFFF || cdOffset == 0xFFFFFFFF {
            throw ZipPackError.corruptedArchive(
                AuraLocalizationContext.localized(
                    zhHans: "暂不支持 ZIP64 超大归档",
                    en: "ZIP64 archives are not supported"
                )
            )
        }

        guard cdOffset >= 0, cdSize >= 0, cdOffset + cdSize <= data.count else {
            throw ZipPackError.corruptedArchive(
                AuraLocalizationContext.localized(
                    zhHans: "中央目录偏移超出文件范围",
                    en: "Central directory offset exceeds file bounds"
                )
            )
        }

        var entries: [CentralDirectoryEntry] = []
        entries.reserveCapacity(min(totalEntries, 256))
        var offset = cdOffset
        let cdEnd = cdOffset + cdSize

        for _ in 0..<totalEntries {
            guard offset + 46 <= cdEnd else {
                throw ZipPackError.corruptedArchive(
                    AuraLocalizationContext.localized(
                        zhHans: "中央目录条目被截断",
                        en: "Central directory entry is truncated"
                    )
                )
            }
            guard readUInt32LE(data, at: offset) == cdSignature else {
                throw ZipPackError.corruptedArchive(
                    AuraLocalizationContext.localized(
                        zhHans: "中央目录签名无效",
                        en: "Invalid central directory signature"
                    )
                )
            }

            let versionMadeBy = readUInt16LE(data, at: offset + 4)
            let generalFlag = readUInt16LE(data, at: offset + 8)
            let method = readUInt16LE(data, at: offset + 10)
            let compressedSize = Int(readUInt32LE(data, at: offset + 20))
            let uncompressedSize = Int(readUInt32LE(data, at: offset + 24))
            let nameLen = Int(readUInt16LE(data, at: offset + 28))
            let extraLen = Int(readUInt16LE(data, at: offset + 30))
            let commentLen = Int(readUInt16LE(data, at: offset + 32))
            let externalAttr = readUInt32LE(data, at: offset + 38)
            let localOffset = Int(readUInt32LE(data, at: offset + 42))

            let headerEnd = offset + 46 + nameLen + extraLen + commentLen
            guard headerEnd <= cdEnd else {
                throw ZipPackError.corruptedArchive(
                    AuraLocalizationContext.localized(
                        zhHans: "中央目录扩展字段超出范围",
                        en: "Central directory extra fields exceed bounds"
                    )
                )
            }

            let nameStart = offset + 46
            let rawName = data.subdata(in: nameStart..<(nameStart + nameLen))

            entries.append(CentralDirectoryEntry(
                versionMadeBy: versionMadeBy,
                generalPurposeFlag: generalFlag,
                compressionMethod: method,
                compressedSize: compressedSize,
                uncompressedSize: uncompressedSize,
                externalFileAttributes: externalAttr,
                localHeaderOffset: localOffset,
                rawNameBytes: rawName
            ))

            offset = headerEnd
        }

        return entries
    }

    private static func resolveCompressedDataRange(
        for entry: CentralDirectoryEntry,
        in data: Data
    ) throws -> Range<Int> {
        let lh = entry.localHeaderOffset
        guard lh >= 0, lh + 30 <= data.count else {
            throw ZipPackError.corruptedArchive(
                AuraLocalizationContext.localized(
                    zhHans: "本地文件头偏移越界",
                    en: "Local file header offset out of bounds"
                )
            )
        }
        guard readUInt32LE(data, at: lh) == localHeaderSignature else {
            throw ZipPackError.corruptedArchive(
                AuraLocalizationContext.localized(
                    zhHans: "本地文件头签名无效",
                    en: "Invalid local file header signature"
                )
            )
        }
        let localNameLen = Int(readUInt16LE(data, at: lh + 26))
        let localExtraLen = Int(readUInt16LE(data, at: lh + 28))
        let dataStart = lh + 30 + localNameLen + localExtraLen
        let dataEnd = dataStart + entry.compressedSize
        guard dataStart >= 0, dataEnd <= data.count else {
            throw ZipPackError.corruptedArchive(
                AuraLocalizationContext.localized(
                    zhHans: "条目压缩数据超出文件范围",
                    en: "Compressed entry data exceeds file bounds"
                )
            )
        }
        return dataStart..<dataEnd
    }

    // MARK: - Streaming Extraction

    private static func extractEntryData(
        archiveData: Data,
        compressedRange: Range<Int>,
        compressionMethod: UInt16,
        to targetURL: URL,
        singleFileLimit: Int,
        remainingTotalBudget: Int,
        limits: ZipSecurityLimits,
        shouldCancel: @Sendable () -> Bool
    ) throws -> Int {
        let fm = FileManager.default
        if fm.fileExists(atPath: targetURL.path) {
            try fm.removeItem(at: targetURL)
        }
        fm.createFile(atPath: targetURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: targetURL)
        defer { try? handle.close() }

        let compressedSize = compressedRange.count
        let effectiveMaxBytes = min(singleFileLimit, remainingTotalBudget)

        if compressionMethod == 0 {
            if compressedSize > singleFileLimit {
                throw ZipPackError.totalSizeExceeded(limitBytes: limits.maxTotalUncompressedBytes)
            }
            if compressedSize > remainingTotalBudget {
                throw ZipPackError.totalSizeExceeded(limitBytes: limits.maxTotalUncompressedBytes)
            }
            var offset = compressedRange.lowerBound
            var written = 0
            while offset < compressedRange.upperBound {
                if shouldCancel() { throw CancellationError() }
                let end = min(offset + streamChunkSize, compressedRange.upperBound)
                try handle.write(contentsOf: archiveData[offset..<end])
                written += (end - offset)
                offset = end
            }
            return written
        }

        // Deflate (method 8): raw RFC 1951 via Apple Compression COMPRESSION_ZLIB
        let dummyDst = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        let dummySrc = UnsafePointer<UInt8>(dummyDst)
        defer { dummyDst.deallocate() }

        var stream = compression_stream(
            dst_ptr: dummyDst,
            dst_size: 0,
            src_ptr: dummySrc,
            src_size: 0,
            state: nil
        )
        let initStatus = compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB)
        guard initStatus == COMPRESSION_STATUS_OK else {
            throw ZipPackError.corruptedArchive(
                AuraLocalizationContext.localized(
                    zhHans: "初始化 Deflate 解压流失败",
                    en: "Failed to initialize Deflate decompression stream"
                )
            )
        }
        defer { compression_stream_destroy(&stream) }

        let dstBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: streamChunkSize)
        defer { dstBuffer.deallocate() }

        var totalWritten = 0

        try archiveData.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.bindMemory(to: UInt8.self).baseAddress else {
                return
            }
            stream.src_ptr = baseAddress.advanced(by: compressedRange.lowerBound)
            stream.src_size = compressedSize

            while true {
                if shouldCancel() { throw CancellationError() }

                stream.dst_ptr = dstBuffer
                stream.dst_size = streamChunkSize

                let flags: Int32 = stream.src_size == 0 ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
                let status = compression_stream_process(&stream, flags)

                let produced = streamChunkSize - stream.dst_size
                if produced > 0 {
                    totalWritten += produced

                    if totalWritten > remainingTotalBudget {
                        throw ZipPackError.totalSizeExceeded(limitBytes: limits.maxTotalUncompressedBytes)
                    }
                    if totalWritten > effectiveMaxBytes {
                        throw ZipPackError.totalSizeExceeded(limitBytes: limits.maxTotalUncompressedBytes)
                    }
                    if totalWritten >= limits.zipBombMinBytesForRatioCheck && compressedSize > 0 {
                        let ratio = Double(totalWritten) / Double(compressedSize)
                        if ratio > limits.maxCompressionRatio {
                            throw ZipPackError.suspiciousCompressionRatio
                        }
                    }

                    let chunk = Data(bytesNoCopy: dstBuffer, count: produced, deallocator: .none)
                    try handle.write(contentsOf: chunk)
                }

                switch status {
                case COMPRESSION_STATUS_OK:
                    continue
                case COMPRESSION_STATUS_END:
                    return
                default:
                    throw ZipPackError.corruptedArchive(
                        AuraLocalizationContext.localized(
                            zhHans: "Deflate 解压数据流损坏",
                            en: "Corrupted Deflate compressed stream"
                        )
                    )
                }
            }
        }

        return totalWritten
    }

    // MARK: - Filename Encoding & Path Validation

    private static func decodeFileName(
        _ rawBytes: Data,
        isUTF8: Bool,
        fallbackIndex: inout Int
    ) -> (name: String, warning: String?) {
        if isUTF8, let s = String(data: rawBytes, encoding: .utf8), !s.isEmpty {
            return (s, nil)
        }
        if let s = String(data: rawBytes, encoding: .utf8), !s.isEmpty {
            return (s, nil)
        }

        let gb18030 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            )
        )
        if let s = String(data: rawBytes, encoding: gb18030), !s.isEmpty {
            return (s, nil)
        }

        let cp437 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.dosLatinUS.rawValue)
            )
        )
        if let s = String(data: rawBytes, encoding: cp437), !s.isEmpty {
            return (s, nil)
        }

        fallbackIndex += 1
        let asciiLossy = String(decoding: rawBytes, as: UTF8.self)
        let ext = (asciiLossy as NSString).pathExtension
        let safeExt = ext.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } && !ext.isEmpty ? ".\(ext)" : ""
        let fallbackName = String(format: "entry_%03d%@", fallbackIndex, safeExt)
        return (
            fallbackName,
            AuraLocalizationContext.localized(
                zhHans: "部分 ZIP 条目文件名无法解码，已自动重命名为 \(fallbackName) 并保留文件内容。",
                en: "Some ZIP entry filenames could not be decoded; automatically renamed to \(fallbackName) while preserving file contents."
            )
        )
    }

    private static func shouldIgnoreMetadataPath(_ normalizedPath: String) -> Bool {
        let components = normalizedPath.split(separator: "/").map(String.init)
        guard let last = components.last else { return true }
        if components.contains("__MACOSX") { return true }
        if last == ".DS_Store" || last.hasPrefix("._") { return true }
        return false
    }

    private static func validateSafeRelativePath(_ normalizedPath: String) -> [String]? {
        guard !normalizedPath.isEmpty, !normalizedPath.contains("\0") else { return nil }
        if normalizedPath.hasPrefix("/") || normalizedPath.hasPrefix("//") { return nil }
        let chars = Array(normalizedPath)
        if chars.count >= 2 && chars[0].isLetter && chars[1] == ":" { return nil }

        let rawComponents = normalizedPath.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        var cleaned: [String] = []
        for comp in rawComponents {
            if comp.isEmpty || comp == "." { continue }
            if comp == ".." { return nil }
            cleaned.append(comp)
        }
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func displayName(from normalizedPath: String) -> String {
        let trimmed = normalizedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if let last = trimmed.split(separator: "/").last {
            return String(last)
        }
        return trimmed.isEmpty
            ? AuraLocalizationContext.localized(zhHans: "(未命名条目)", en: "(Unnamed entry)")
            : trimmed
    }

    private static func readUInt16LE(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
