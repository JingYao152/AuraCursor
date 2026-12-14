import CoreGraphics
import Foundation

public enum XcursorError: Error, LocalizedError, Equatable {
    case empty
    case fileTooLarge(Int)
    case notXcursor
    case truncated(String)
    case tooManyEntries(Int)
    case pixelBudgetExceeded
    case invalidImage(String)
    case encodedOutputTooLarge(Int)
    case noValidCursors

    public var errorDescription: String? {
        switch self {
        case .empty:
            return AuraLocalizationContext.localized(zhHans: "Xcursor 文件为空", en: "Xcursor file is empty")
        case .fileTooLarge(let bytes):
            return AuraLocalizationContext.localized(
                zhHans: "Xcursor 文件超过 20 MB 限制（\(bytes) 字节）",
                en: "Xcursor file exceeds the 20 MB limit (\(bytes) bytes)"
            )
        case .notXcursor:
            return AuraLocalizationContext.localized(
                zhHans: "这不是有效的 Linux Xcursor 二进制文件（缺少 Xcur 魔数）",
                en: "Not a valid Linux Xcursor binary (missing Xcur magic header)"
            )
        case .truncated(let context):
            return AuraLocalizationContext.localized(
                zhHans: "Xcursor 数据被截断：\(context)",
                en: "Xcursor data is truncated: \(context)"
            )
        case .tooManyEntries(let count):
            return AuraLocalizationContext.localized(
                zhHans: "Xcursor 条目或帧数超过安全上限（\(count)）",
                en: "Xcursor entry or frame count exceeds the safety limit (\(count))"
            )
        case .pixelBudgetExceeded:
            return AuraLocalizationContext.localized(
                zhHans: "Xcursor 总解码像素超过安全预算上限（64M 像素）",
                en: "Total decoded Xcursor pixels exceed the 64M pixel safety budget"
            )
        case .invalidImage(let reason):
            return AuraLocalizationContext.localized(
                zhHans: "Xcursor 图像块无效：\(reason)",
                en: "Invalid Xcursor image chunk: \(reason)"
            )
        case .encodedOutputTooLarge(let bytes):
            return AuraLocalizationContext.localized(
                zhHans: "转换后的光标文件超过 10 MB 限制（\(bytes) 字节）",
                en: "Converted cursor file exceeds the 10 MB limit (\(bytes) bytes)"
            )
        case .noValidCursors:
            return AuraLocalizationContext.localized(
                zhHans: "Xcursor 目录或文件中未找到任何有效光标",
                en: "No valid cursors found in Xcursor file or folder"
            )
        }
    }
}

public struct XcursorConvertedCursor: Sendable {
    public let role: CursorRole?
    public let sourceName: String
    public let fileName: String
    public let data: Data
    public let isAnimated: Bool
}

public struct XcursorThemeImportOutcome: Sendable {
    public let themeName: String
    public let cursors: [XcursorConvertedCursor]
    public let skipped: [(name: String, reason: String)]
}

public enum XcursorRoleMapper {
    public static func role(forXcursorName rawName: String) -> CursorRole? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch name {
        case "left_ptr", "default", "arrow", "top_left_arrow":
            return .arrow
        case "xterm", "text", "ibeam":
            return .ibeam
        case "hand2", "hand1", "pointer", "pointing_hand", "e29285e634086352946a0e7090d73106", "9d800788f1b08800ae810202380a0822":
            return .hand
        case "wait", "watch", "clock":
            return .wait
        case "left_ptr_watch", "progress", "half-busy", "08e8e1c95fe2fc01f976f1e063a24ccd", "3ecb610c1bf2410f44200f48c40d3599":
            return .appStarting
        case "question_arrow", "help", "whats_this", "d9ce0ab605698f320427677b458ad60b":
            return .help
        case "crosshair", "cross", "tcross", "plus", "cell":
            return .cross
        case "not-allowed", "no-drop", "crossed_circle", "forbidden", "pirate", "03b6e0fcb3499374a867c041f52298f0":
            return .no
        case "ns-resize", "v_double_arrow", "sb_v_double_arrow", "size_ver", "row-resize", "n-resize", "s-resize":
            return .sizeNS
        case "ew-resize", "h_double_arrow", "sb_h_double_arrow", "size_hor", "col-resize", "e-resize", "w-resize":
            return .sizeWE
        case "nwse-resize", "bd_double_arrow", "size_fdiag", "nw-resize", "se-resize", "c7088f0f3e6c8088236ef8e1e3e70000":
            return .sizeNWSE
        case "nesw-resize", "fd_double_arrow", "size_bdiag", "ne-resize", "sw-resize", "fcf1c3c7cd4491d801f1e1c78f100000":
            return .sizeNESW
        case "fleur", "all-scroll", "move", "size_all", "grabbing", "closedhand":
            return .sizeAll
        case "pencil", "handwriting":
            return .handwriting
        case "center_ptr", "up_arrow":
            return .upArrow
        default:
            return nil
        }
    }
}

public enum XcursorParser {
    public static let magic = Data("Xcur".utf8)
    public static let imageChunkType: UInt32 = 0xfffd0002
    public static let maxFileBytes = 20 * 1024 * 1024
    public static let maxEncodedBytes = 10 * 1024 * 1024
    public static let maxImageEdge = 1024
    public static let maxFrames = 500
    public static let maxTocEntries = 2048
    public static let maxTotalDecodedPixels = 64_000_000

    public static func looksLikeXcursor(_ data: Data) -> Bool {
        data.count >= 4 && data.prefix(4) == magic
    }

    public static func looksLikeXcursorFile(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 4) else { return false }
        return head == magic
    }

    private struct RawXcursorImage {
        let nominalSize: Int
        let image: CGImage
        let hotX: Int
        let hotY: Int
        let delayMs: UInt32
    }

    public static func parseAndConvert(_ data: Data, sourceName: String, role: CursorRole?) throws -> XcursorConvertedCursor {
        guard !data.isEmpty else { throw XcursorError.empty }
        guard data.count <= maxFileBytes else { throw XcursorError.fileTooLarge(data.count) }
        guard looksLikeXcursor(data) else { throw XcursorError.notXcursor }
        guard data.count >= 16 else {
            throw XcursorError.truncated(
                AuraLocalizationContext.localized(zhHans: "文件头不足 16 字节", en: "Header is shorter than 16 bytes")
            )
        }

        let headerSize = Int(readUInt32LE(data, at: 4))
        let ntoc = Int(readUInt32LE(data, at: 12))
        guard headerSize >= 16, headerSize <= data.count else {
            throw XcursorError.truncated(
                AuraLocalizationContext.localized(zhHans: "文件头长度无效", en: "Invalid header length")
            )
        }
        guard ntoc > 0, ntoc <= maxTocEntries else {
            throw XcursorError.tooManyEntries(ntoc)
        }
        guard let tocBytes = ntoc.multipliedReportingOverflow(by: 12).overflow ? nil : ntoc * 12,
              headerSize + tocBytes <= data.count else {
            throw XcursorError.truncated(
                AuraLocalizationContext.localized(zhHans: "TOC 目录表被截断", en: "TOC table is truncated")
            )
        }

        let tocEnd = headerSize + tocBytes
        var decodedByNominal: [Int: [RawXcursorImage]] = [:]
        var occupiedRanges: [Range<Int>] = []
        var totalPixels = 0

        for idx in 0..<ntoc {
            let tocOffset = headerSize + idx * 12
            let type = readUInt32LE(data, at: tocOffset)
            let subtype = Int(readUInt32LE(data, at: tocOffset + 4))
            let position = Int(readUInt32LE(data, at: tocOffset + 8))

            guard type == imageChunkType else { continue }
            guard position >= tocEnd, position + 36 <= data.count else {
                throw XcursorError.truncated(
                    AuraLocalizationContext.localized(zhHans: "图像块头越界", en: "Image chunk header out of bounds")
                )
            }

            let chunkHeader = Int(readUInt32LE(data, at: position))
            let chunkType = readUInt32LE(data, at: position + 4)
            guard chunkHeader >= 36, chunkType == imageChunkType else { continue }

            let width = Int(readUInt32LE(data, at: position + 16))
            let height = Int(readUInt32LE(data, at: position + 20))
            let xhot = Int(readUInt32LE(data, at: position + 24))
            let yhot = Int(readUInt32LE(data, at: position + 28))
            let delayMs = readUInt32LE(data, at: position + 32)

            guard width > 0, height > 0, width <= maxImageEdge, height <= maxImageEdge else {
                throw XcursorError.invalidImage(
                    AuraLocalizationContext.localized(
                        zhHans: "尺寸超限（\(width)×\(height)）",
                        en: "Dimensions out of bounds (\(width)×\(height))"
                    )
                )
            }
            let pixelCount = width * height
            totalPixels += pixelCount
            guard totalPixels <= maxTotalDecodedPixels else {
                throw XcursorError.pixelBudgetExceeded
            }

            let pixelBytes = pixelCount * 4
            let pixelStart = position + chunkHeader
            guard pixelStart <= data.count, pixelBytes <= data.count - pixelStart else {
                throw XcursorError.truncated(
                    AuraLocalizationContext.localized(zhHans: "图像像素区被截断", en: "Image pixel payload is truncated")
                )
            }

            // 防御不同起始偏移但字节区间重叠的放大攻击
            let chunkRange = position..<(pixelStart + pixelBytes)
            guard !occupiedRanges.contains(where: { $0.overlaps(chunkRange) }) else {
                throw XcursorError.invalidImage(
                    AuraLocalizationContext.localized(
                        zhHans: "检测到重复或重叠的 TOC 块区间",
                        en: "Duplicate or overlapping TOC chunk ranges detected"
                    )
                )
            }
            occupiedRanges.append(chunkRange)

            // 复制像素并钳制非法预乘通道（rgb <= a）
            var bgra = [UInt8](repeating: 0, count: pixelBytes)
            data.copyBytes(to: &bgra, from: pixelStart..<(pixelStart + pixelBytes))
            for i in stride(from: 0, to: pixelBytes, by: 4) {
                let a = bgra[i + 3]
                if bgra[i] > a { bgra[i] = a }
                if bgra[i + 1] > a { bgra[i + 1] = a }
                if bgra[i + 2] > a { bgra[i + 2] = a }
            }

            let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            guard let provider = CGDataProvider(data: Data(bgra) as CFData),
                  let cgImage = CGImage(
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bitsPerPixel: 32,
                      bytesPerRow: width * 4,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                      provider: provider,
                      decode: nil,
                      shouldInterpolate: true,
                      intent: .defaultIntent
                  ) else {
                throw XcursorError.invalidImage(
                    AuraLocalizationContext.localized(zhHans: "无法构造 CGImage", en: "Failed to construct image")
                )
            }

            let groupKey = subtype > 0 ? subtype : max(width, height)
            let clampedHotX = min(max(0, xhot), width - 1)
            let clampedHotY = min(max(0, yhot), height - 1)
            let item = RawXcursorImage(
                nominalSize: groupKey,
                image: cgImage,
                hotX: clampedHotX,
                hotY: clampedHotY,
                delayMs: delayMs
            )
            decodedByNominal[groupKey, default: []].append(item)
            if (decodedByNominal[groupKey]?.count ?? 0) > maxFrames {
                throw XcursorError.tooManyEntries(decodedByNominal[groupKey]?.count ?? 0)
            }
        }

        guard !decodedByNominal.isEmpty else {
            throw XcursorError.noValidCursors
        }

        let safeBase = (role?.rawValue ?? sourceName)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")

        let hasAnimatedGroup = decodedByNominal.values.contains { $0.count > 1 }
        if hasAnimatedGroup {
            // 优先选择最接近 32–48 px 的动画尺寸组，避免把 96/128px 动画当巨型光标注册
            let animatedSizes = decodedByNominal.filter { $0.value.count > 1 }.keys
            let chosenKey = animatedSizes.min { lhs, rhs in
                let d1 = abs(lhs - 40)
                let d2 = abs(rhs - 40)
                return d1 != d2 ? d1 < d2 : lhs < rhs
            } ?? animatedSizes.first!

            let rawFrames = decodedByNominal[chosenKey] ?? []
            let frames = rawFrames.map { raw -> (image: CGImage, delay: TimeInterval, hotX: Int, hotY: Int) in
                let delaySec = raw.delayMs > 0 ? Double(raw.delayMs) / 1000.0 : 0.1
                return (image: raw.image, delay: delaySec, hotX: raw.hotX, hotY: raw.hotY)
            }
            let aniData = try CapeParser.encodeAniFromFrames(frames: frames)
            guard aniData.count <= maxEncodedBytes else {
                throw XcursorError.encodedOutputTooLarge(aniData.count)
            }
            return XcursorConvertedCursor(
                role: role,
                sourceName: sourceName,
                fileName: "\(safeBase).ani",
                data: aniData,
                isAnimated: true
            )
        } else {
            // 静态多尺寸：保留每个尺寸各自的精确热点，超出 10 MB 时裁剪超大尺寸
            var entries: [CapeParser.CurEncodeEntry] = decodedByNominal
                .keys
                .sorted()
                .compactMap { decodedByNominal[$0]?.first }
                .map { CapeParser.CurEncodeEntry(image: $0.image, hotX: $0.hotX, hotY: $0.hotY) }

            var curData = try CapeParser.encodeMultiSizeCur(entries: entries)
            while curData.count > maxEncodedBytes && entries.count > 1 {
                entries.removeLast()
                curData = try CapeParser.encodeMultiSizeCur(entries: entries)
            }
            guard curData.count <= maxEncodedBytes else {
                throw XcursorError.encodedOutputTooLarge(curData.count)
            }
            return XcursorConvertedCursor(
                role: role,
                sourceName: sourceName,
                fileName: "\(safeBase).cur",
                data: curData,
                isAnimated: false
            )
        }
    }

    private static func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
        let base = data.startIndex + offset
        return UInt32(data[base])
            | (UInt32(data[base + 1]) << 8)
            | (UInt32(data[base + 2]) << 16)
            | (UInt32(data[base + 3]) << 24)
    }
}

public enum XcursorThemeImporter {
    public static let maxScannedFiles = 512

    public static func looksLikeXcursorThemeFolder(_ folderURL: URL) -> Bool {
        let fm = FileManager.default
        let cursorsSubdir = folderURL.appendingPathComponent("cursors", isDirectory: true)
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: cursorsSubdir.path, isDirectory: &isDir), isDir.boolValue {
            return true
        }
        guard let children = try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else {
            return false
        }
        for child in children.prefix(32) {
            if XcursorParser.looksLikeXcursorFile(at: child) {
                return true
            }
        }
        return false
    }

    public static func importTheme(from folderURL: URL) throws -> XcursorThemeImportOutcome {
        let fm = FileManager.default
        let rootRealURL = folderURL.resolvingSymlinksInPath().standardizedFileURL
        let rootPrefix = rootRealURL.path.hasSuffix("/") ? rootRealURL.path : rootRealURL.path + "/"

        let themeName = parseIndexThemeName(in: folderURL, rootPrefix: rootPrefix) ?? folderURL.lastPathComponent
        let cursorsDir = folderURL.appendingPathComponent("cursors", isDirectory: true)
        var isDir: ObjCBool = false
        let scanDir = (fm.fileExists(atPath: cursorsDir.path, isDirectory: &isDir) && isDir.boolValue) ? cursorsDir : folderURL

        guard let rawItems = try? fm.contentsOfDirectory(
            at: scanDir,
            includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw XcursorError.noValidCursors
        }

        struct Candidate {
            let url: URL
            let name: String
            let role: CursorRole?
            let priority: Int
        }

        let candidates: [Candidate] = rawItems.prefix(maxScannedFiles).map { url in
            let name = url.lastPathComponent
            let role = XcursorRoleMapper.role(forXcursorName: name)
            return Candidate(url: url, name: name, role: role, priority: role?.priority ?? 999)
        }.sorted { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
            return lhs.name < rhs.name
        }

        var imported: [XcursorConvertedCursor] = []
        var skipped: [(name: String, reason: String)] = []
        var seenPhysicalPaths: Set<String> = []

        for item in candidates {
            // 跳过 index.theme 等说明文件
            if item.name.lowercased() == "index.theme" || item.name.lowercased().hasSuffix(".txt") || item.name.lowercased().hasSuffix(".md") {
                continue
            }

            // 检测符号链接越界与循环链接
            let resolvedURL = item.url.resolvingSymlinksInPath().standardizedFileURL
            let resolvedPath = resolvedURL.path

            guard resolvedPath.hasPrefix(rootPrefix) else {
                skipped.append((
                    name: item.name,
                    reason: AuraLocalizationContext.localized(
                        zhHans: "已拦截：符号链接指向主题目录之外",
                        en: "Blocked: symbolic link points outside the theme directory"
                    )
                ))
                continue
            }

            // 检查目标是否为真实存在的普通文件（拒绝循环符号链接、目录、FIFO/socket/设备）
            var targetIsDir: ObjCBool = false
            guard fm.fileExists(atPath: resolvedPath, isDirectory: &targetIsDir) else {
                skipped.append((
                    name: item.name,
                    reason: AuraLocalizationContext.localized(
                        zhHans: "已跳过：符号链接失效或存在循环链接",
                        en: "Skipped: broken or circular symbolic link"
                    )
                ))
                continue
            }
            if targetIsDir.boolValue {
                continue
            }
            let values = try? resolvedURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values?.isRegularFile == true else {
                skipped.append((
                    name: item.name,
                    reason: AuraLocalizationContext.localized(
                        zhHans: "已跳过：非普通文件",
                        en: "Skipped: not a regular file"
                    )
                ))
                continue
            }
            if let fileSize = values?.fileSize, fileSize > XcursorParser.maxFileBytes {
                skipped.append((
                    name: item.name,
                    reason: XcursorError.fileTooLarge(fileSize).errorDescription
                        ?? AuraLocalizationContext.localized(zhHans: "文件过大", en: "File is too large")
                ))
                continue
            }

            // 同物理文件按 CursorRole.priority 去重
            guard seenPhysicalPaths.insert(resolvedPath).inserted else {
                continue
            }

            guard XcursorParser.looksLikeXcursorFile(at: resolvedURL) else {
                continue
            }

            do {
                let data = try Data(contentsOf: resolvedURL)
                let converted = try XcursorParser.parseAndConvert(data, sourceName: item.name, role: item.role)
                imported.append(converted)
            } catch {
                let reason = (error as? LocalizedError)?.errorDescription
                    ?? AuraLocalizationContext.localized(zhHans: "无法解析光标文件", en: "Failed to parse cursor file")
                skipped.append((name: item.name, reason: reason))
            }
        }

        guard !imported.isEmpty else {
            throw XcursorError.noValidCursors
        }

        return XcursorThemeImportOutcome(
            themeName: themeName,
            cursors: imported,
            skipped: skipped
        )
    }

    private static func parseIndexThemeName(in folderURL: URL, rootPrefix: String) -> String? {
        let indexURL = folderURL.appendingPathComponent("index.theme")
        let resolvedURL = indexURL.resolvingSymlinksInPath().standardizedFileURL
        guard resolvedURL.path.hasPrefix(rootPrefix) else { return nil }
        let values = try? resolvedURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true, (values?.fileSize ?? 0) <= 65_536 else { return nil }
        guard let text = try? String(contentsOf: resolvedURL, encoding: .utf8) else { return nil }
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("Name=") {
                let value = String(line.dropFirst("Name=".count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { return value }
            }
        }
        return nil
    }
}
