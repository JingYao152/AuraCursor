import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum CapeParseError: Error, LocalizedError, Equatable {
    case fileTooLarge(Int)
    case empty
    case invalidPlist
    case tooManyCursors(Int)
    case noValidCursors
    case invalidCursorEntry(String)

    public var errorDescription: String? {
        switch self {
        case .fileTooLarge(let bytes):
            return AuraLocalizationContext.localized(
                zhHans: "Cape 方案超过 50 MB 限制（\(bytes) 字节）",
                en: "Cape package exceeds the 50 MB limit (\(bytes) bytes)"
            )
        case .empty:
            return AuraLocalizationContext.localized(zhHans: "Cape 文件为空", en: "Cape file is empty")
        case .invalidPlist:
            return AuraLocalizationContext.localized(
                zhHans: "这不是有效的 .cape 方案文件（需要 macOS Property List 格式）",
                en: "Not a valid .cape package file (macOS Property List format required)"
            )
        case .tooManyCursors(let count):
            return AuraLocalizationContext.localized(
                zhHans: "Cape 方案包含过多光标（\(count)，上限 64）",
                en: "Cape package contains too many cursors (\(count); limit is 64)"
            )
        case .noValidCursors:
            return AuraLocalizationContext.localized(
                zhHans: "Cape 方案中没有可识别的有效光标图像",
                en: "Cape package contains no recognizable valid cursor images"
            )
        case .invalidCursorEntry(let reason):
            return AuraLocalizationContext.localized(
                zhHans: "Cape 光标条目无效：\(reason)",
                en: "Invalid Cape cursor entry: \(reason)"
            )
        }
    }
}

public struct CapeImportedCursor: Sendable {
    public let role: CursorRole?
    public let originalKey: String
    public let fileName: String
    public let data: Data
    public let hotspot: CGPoint
    public let isAnimated: Bool
}

public struct CapeImportOutcome: Sendable {
    public let capeName: String
    public let author: String?
    public let cursors: [CapeImportedCursor]
    public let skipped: [(key: String, reason: String)]
}

public struct CapeExportRoleInput {
    public let role: CursorRole
    public let hotspot: CGPoint
    public let frameCount: Int
    public let frameDuration: TimeInterval
    public let pointsWidth: Int
    public let pointsHeight: Int
    public let representations: [CGImage]

    public init(
        role: CursorRole,
        hotspot: CGPoint,
        frameCount: Int,
        frameDuration: TimeInterval,
        pointsWidth: Int,
        pointsHeight: Int,
        representations: [CGImage]
    ) {
        self.role = role
        self.hotspot = hotspot
        self.frameCount = frameCount
        self.frameDuration = frameDuration
        self.pointsWidth = pointsWidth
        self.pointsHeight = pointsHeight
        self.representations = representations
    }
}

public enum CapeCursorKeyMapper {
    public static func role(forCapeKey key: String) -> CursorRole? {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        for role in CursorRole.systemApplicableRoles {
            if let spec = role.cgsKeySpec {
                if spec.primary.lowercased() == lower {
                    return role
                }
                if let sVar = spec.sVariant, sVar.lowercased() == lower {
                    return role
                }
            }
        }

        switch lower {
        case "arrow", "com.apple.cursor.arrow":
            return .arrow
        case "ibeam", "com.apple.cursor.ibeam", "com.apple.coregraphics.ibeamxor":
            return .ibeam
        case "pointinghand", "hand", "link", "com.apple.cursor.pointinghand":
            return .hand
        case "wait", "busy", "com.apple.cursor.wait":
            return .wait
        case "busybutclickable", "appstarting":
            return .appStarting
        case "help", "com.apple.cursor.help":
            return .help
        case "cross", "crosshair", "com.apple.cursor.cross":
            return .cross
        case "notallowed", "no", "forbidden", "com.apple.cursor.notallowed":
            return .no
        case "resizenorthsouth", "resizeupdown", "sizens":
            return .sizeNS
        case "resizeeastwest", "resizeleftright", "sizewe":
            return .sizeWE
        case "resizenorthwestsoutheast", "sizenwse":
            return .sizeNWSE
        case "resizenortheastsouthwest", "sizenesw":
            return .sizeNESW
        case "move", "sizeall", "com.apple.coregraphics.move":
            return .sizeAll
        default:
            return nil
        }
    }
}

public enum CapeParser {
    public static let maxFileBytes = 50 * 1024 * 1024
    public static let maxCursorEntries = 64
    public static let maxImageEdge = 1024
    public static let maxFrames = 500

    public static func parse(_ data: Data, fallbackName: String? = nil) throws -> CapeImportOutcome {
        guard !data.isEmpty else {
            throw CapeParseError.empty
        }
        guard data.count <= maxFileBytes else {
            throw CapeParseError.fileTooLarge(data.count)
        }

        let plistObject: Any
        do {
            plistObject = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        } catch {
            throw CapeParseError.invalidPlist
        }

        guard let root = plistObject as? [String: Any],
              let cursorsDict = root["Cursors"] as? [String: Any] else {
            throw CapeParseError.invalidPlist
        }

        guard cursorsDict.count <= maxCursorEntries else {
            throw CapeParseError.tooManyCursors(cursorsDict.count)
        }

        let rawName = (root["CapeName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedFallback = fallbackName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let defaultName = (resolvedFallback?.isEmpty == false)
            ? resolvedFallback!
            : AuraLocalizationContext.localized(zhHans: "已导入 Cape 方案", en: "Imported Cape")
        let capeName = (rawName?.isEmpty == false) ? rawName! : defaultName
        let rawAuthor = (root["Author"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let author = (rawAuthor?.isEmpty == false) ? rawAuthor : nil

        var imported: [CapeImportedCursor] = []
        var skipped: [(key: String, reason: String)] = []

        for key in cursorsDict.keys.sorted() {
            guard let entryDict = cursorsDict[key] as? [String: Any] else {
                skipped.append((
                    key: key,
                    reason: AuraLocalizationContext.localized(zhHans: "条目结构无效", en: "Invalid entry structure")
                ))
                continue
            }

            let role = CapeCursorKeyMapper.role(forCapeKey: key)
            do {
                let converted = try convertCursorEntry(key: key, role: role, dict: entryDict)
                imported.append(converted)
            } catch {
                let reason = (error as? LocalizedError)?.errorDescription
                    ?? AuraLocalizationContext.localized(zhHans: "无法解析光标条目", en: "Failed to parse cursor entry")
                skipped.append((key: key, reason: reason))
            }
        }

        guard !imported.isEmpty else {
            throw CapeParseError.noValidCursors
        }

        return CapeImportOutcome(
            capeName: capeName,
            author: author,
            cursors: imported,
            skipped: skipped
        )
    }

    private static func convertCursorEntry(
        key: String,
        role: CursorRole?,
        dict: [String: Any]
    ) throws -> CapeImportedCursor {
        guard let reps = dict["Representations"] as? [Data], !reps.isEmpty else {
            throw CapeParseError.invalidCursorEntry(
                AuraLocalizationContext.localized(
                    zhHans: "\(key) 缺少图像 Representations",
                    en: "\(key) is missing image Representations"
                )
            )
        }

        let rawFrameCount = (dict["FrameCount"] as? NSNumber)?.intValue ?? 1
        guard rawFrameCount >= 1, rawFrameCount <= maxFrames else {
            throw CapeParseError.invalidCursorEntry(
                AuraLocalizationContext.localized(
                    zhHans: "\(key) 帧数无效（\(rawFrameCount)）",
                    en: "\(key) has an invalid frame count (\(rawFrameCount))"
                )
            )
        }

        let frameDuration = (dict["FrameDuration"] as? NSNumber)?.doubleValue ?? 0.1
        let pointsWide = (dict["PointsWide"] as? NSNumber)?.doubleValue ?? 32
        let pointsHigh = (dict["PointsHigh"] as? NSNumber)?.doubleValue ?? 32
        let hotX = (dict["HotSpotX"] as? NSNumber)?.doubleValue ?? 0
        let hotY = (dict["HotSpotY"] as? NSNumber)?.doubleValue ?? 0

        guard pointsWide.isFinite, pointsHigh.isFinite, pointsWide > 0, pointsHigh > 0,
              hotX.isFinite, hotY.isFinite, frameDuration.isFinite, frameDuration >= 0 else {
            throw CapeParseError.invalidCursorEntry(
                AuraLocalizationContext.localized(
                    zhHans: "\(key) 包含非有限尺寸或热点数值",
                    en: "\(key) contains non-finite dimensions or hotspot values"
                )
            )
        }

        var decodedImages: [CGImage] = []
        for repData in reps {
            if let source = CGImageSourceCreateWithData(repData as CFData, nil),
               let img = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                let isDivisible = rawFrameCount == 1 || (img.height % rawFrameCount == 0)
                let perFrameH = img.height / rawFrameCount
                if isDivisible, img.width > 0, img.width <= maxImageEdge, perFrameH > 0, perFrameH <= maxImageEdge {
                    decodedImages.append(img)
                }
            }
        }
        guard !decodedImages.isEmpty else {
            throw CapeParseError.invalidCursorEntry(
                AuraLocalizationContext.localized(
                    zhHans: "\(key) 图像无法解码或尺寸超过 \(maxImageEdge) px",
                    en: "\(key) image could not be decoded or exceeds \(maxImageEdge) px"
                )
            )
        }

        let safeBaseName = (role?.rawValue ?? key.replacingOccurrences(of: "/", with: "_"))
            .replacingOccurrences(of: ":", with: "_")

        if rawFrameCount == 1 {
            let curData = try encodeMultiSizeCur(
                images: decodedImages,
                pointsWide: pointsWide,
                pointsHigh: pointsHigh,
                hotX: hotX,
                hotY: hotY
            )
            return CapeImportedCursor(
                role: role,
                originalKey: key,
                fileName: "\(safeBaseName).cur",
                data: curData,
                hotspot: CGPoint(x: max(0, hotX.rounded()), y: max(0, hotY.rounded())),
                isAnimated: false
            )
        } else {
            let sorted = decodedImages.sorted { $0.width * $0.height > $1.width * $1.height }
            let sheet = sorted[0]
            let aniData = try encodeAniFromSpriteSheet(
                sheet: sheet,
                frameCount: rawFrameCount,
                frameDuration: frameDuration,
                pointsWide: pointsWide,
                pointsHigh: pointsHigh,
                hotX: hotX,
                hotY: hotY
            )
            return CapeImportedCursor(
                role: role,
                originalKey: key,
                fileName: "\(safeBaseName).ani",
                data: aniData,
                hotspot: CGPoint(x: max(0, hotX.rounded()), y: max(0, hotY.rounded())),
                isAnimated: true
            )
        }
    }

    public struct CurEncodeEntry {
        public let image: CGImage
        public let hotX: Int
        public let hotY: Int

        public init(image: CGImage, hotX: Int, hotY: Int) {
            self.image = image
            self.hotX = hotX
            self.hotY = hotY
        }
    }

    public static func encodeMultiSizeCur(entries: [CurEncodeEntry]) throws -> Data {
        var byEdge: [String: CurEncodeEntry] = [:]
        for entry in entries {
            byEdge["\(entry.image.width)x\(entry.image.height)"] = entry
        }
        let unique = byEdge.values.sorted { $0.image.width * $0.image.height < $1.image.width * $1.image.height }
        guard !unique.isEmpty, unique.count <= 32 else {
            throw CapeParseError.invalidCursorEntry(
                AuraLocalizationContext.localized(
                    zhHans: "静态光标表征数量无效",
                    en: "Invalid static cursor representation count"
                )
            )
        }

        var pngPayloads: [(img: CGImage, png: Data, hx: UInt16, hy: UInt16)] = []
        for entry in unique {
            guard let png = pngData(from: entry.image) else {
                throw CapeParseError.invalidCursorEntry(
                    AuraLocalizationContext.localized(zhHans: "PNG 编码失败", en: "Failed to encode PNG")
                )
            }
            let clampedX = UInt16(min(max(0, entry.hotX), max(0, entry.image.width - 1)))
            let clampedY = UInt16(min(max(0, entry.hotY), max(0, entry.image.height - 1)))
            pngPayloads.append((entry.image, png, clampedX, clampedY))
        }

        var data = Data()
        appendUInt16LE(&data, 0)
        appendUInt16LE(&data, 2)
        appendUInt16LE(&data, UInt16(pngPayloads.count))

        var offset = UInt32(6 + pngPayloads.count * 16)
        for item in pngPayloads {
            let wByte: UInt8 = item.img.width >= 256 ? 0 : UInt8(item.img.width)
            let hByte: UInt8 = item.img.height >= 256 ? 0 : UInt8(item.img.height)
            data.append(wByte)
            data.append(hByte)
            data.append(0)
            data.append(0)
            appendUInt16LE(&data, item.hx)
            appendUInt16LE(&data, item.hy)
            appendUInt32LE(&data, UInt32(item.png.count))
            appendUInt32LE(&data, offset)
            offset += UInt32(item.png.count)
        }

        for item in pngPayloads {
            data.append(item.png)
        }
        return data
    }

    public static func encodeAniFromFrames(
        frames: [(image: CGImage, delay: TimeInterval, hotX: Int, hotY: Int)]
    ) throws -> Data {
        guard !frames.isEmpty, frames.count <= maxFrames else {
            throw CapeParseError.invalidCursorEntry(
                AuraLocalizationContext.localized(
                    zhHans: "动画帧数量无效（\(frames.count)）",
                    en: "Invalid animation frame count (\(frames.count))"
                )
            )
        }

        var frameCurChunks: [Data] = []
        var jiffiesList: [UInt32] = []
        frameCurChunks.reserveCapacity(frames.count)
        jiffiesList.reserveCapacity(frames.count)

        for frame in frames {
            guard frame.image.width > 0, frame.image.height > 0,
                  frame.image.width <= maxImageEdge, frame.image.height <= maxImageEdge else {
                throw CapeParseError.invalidCursorEntry(
                    AuraLocalizationContext.localized(zhHans: "动画帧尺寸无效", en: "Invalid animation frame dimensions")
                )
            }
            let cur = try encodeMultiSizeCur(entries: [
                CurEncodeEntry(image: frame.image, hotX: frame.hotX, hotY: frame.hotY)
            ])
            frameCurChunks.append(cur)
            let safeDelay = frame.delay.isFinite && frame.delay > 0 ? frame.delay : 0.1
            let jiffies = UInt32(max(1, Int((safeDelay * 60.0).rounded())))
            jiffiesList.append(jiffies)
        }

        var framPayload = Data("fram".utf8)
        for cur in frameCurChunks {
            framPayload.append(contentsOf: "icon".utf8)
            appendUInt32LE(&framPayload, UInt32(cur.count))
            framPayload.append(cur)
            if cur.count % 2 == 1 {
                framPayload.append(0)
            }
        }

        let defaultJiffies = jiffiesList.first ?? 6
        var anih = Data()
        appendUInt32LE(&anih, 36)
        appendUInt32LE(&anih, UInt32(frames.count))
        appendUInt32LE(&anih, UInt32(frames.count))
        appendUInt32LE(&anih, 0)
        appendUInt32LE(&anih, 0)
        appendUInt32LE(&anih, 0)
        appendUInt32LE(&anih, 1)
        appendUInt32LE(&anih, defaultJiffies)
        appendUInt32LE(&anih, 1)

        var rate = Data()
        for j in jiffiesList {
            appendUInt32LE(&rate, j)
        }

        var aconBody = Data("ACON".utf8)
        aconBody.append(contentsOf: "anih".utf8)
        appendUInt32LE(&aconBody, UInt32(anih.count))
        aconBody.append(anih)

        aconBody.append(contentsOf: "rate".utf8)
        appendUInt32LE(&aconBody, UInt32(rate.count))
        aconBody.append(rate)

        aconBody.append(contentsOf: "LIST".utf8)
        appendUInt32LE(&aconBody, UInt32(framPayload.count))
        aconBody.append(framPayload)

        var riff = Data("RIFF".utf8)
        appendUInt32LE(&riff, UInt32(aconBody.count))
        riff.append(aconBody)
        return riff
    }

    static func encodeMultiSizeCur(
        images: [CGImage],
        pointsWide: Double,
        pointsHigh: Double,
        hotX: Double,
        hotY: Double
    ) throws -> Data {
        var byEdge: [String: CGImage] = [:]
        for img in images {
            byEdge["\(img.width)x\(img.height)"] = img
        }
        let unique = byEdge.values.sorted { $0.width * $0.height < $1.width * $1.height }
        guard !unique.isEmpty, unique.count <= 32 else {
            throw CapeParseError.invalidCursorEntry(
                AuraLocalizationContext.localized(
                    zhHans: "静态光标表征数量无效",
                    en: "Invalid static cursor representation count"
                )
            )
        }

        var pngPayloads: [(img: CGImage, png: Data, hx: UInt16, hy: UInt16)] = []
        for img in unique {
            guard let png = pngData(from: img) else {
                throw CapeParseError.invalidCursorEntry(
                    AuraLocalizationContext.localized(zhHans: "PNG 编码失败", en: "Failed to encode PNG")
                )
            }
            let scaleX = Double(img.width) / max(1.0, pointsWide)
            let scaleY = Double(img.height) / max(1.0, pointsHigh)
            let clampedX = UInt16(min(max(0, Int((hotX * scaleX).rounded())), max(0, img.width - 1)))
            let clampedY = UInt16(min(max(0, Int((hotY * scaleY).rounded())), max(0, img.height - 1)))
            pngPayloads.append((img, png, clampedX, clampedY))
        }

        var data = Data()
        appendUInt16LE(&data, 0)
        appendUInt16LE(&data, 2)
        appendUInt16LE(&data, UInt16(pngPayloads.count))

        var offset = UInt32(6 + pngPayloads.count * 16)
        for item in pngPayloads {
            let wByte: UInt8 = item.img.width >= 256 ? 0 : UInt8(item.img.width)
            let hByte: UInt8 = item.img.height >= 256 ? 0 : UInt8(item.img.height)
            data.append(wByte)
            data.append(hByte)
            data.append(0)
            data.append(0)
            appendUInt16LE(&data, item.hx)
            appendUInt16LE(&data, item.hy)
            appendUInt32LE(&data, UInt32(item.png.count))
            appendUInt32LE(&data, offset)
            offset += UInt32(item.png.count)
        }

        for item in pngPayloads {
            data.append(item.png)
        }
        return data
    }

    static func encodeAniFromSpriteSheet(
        sheet: CGImage,
        frameCount: Int,
        frameDuration: TimeInterval,
        pointsWide: Double,
        pointsHigh: Double,
        hotX: Double,
        hotY: Double
    ) throws -> Data {
        let frameWidth = sheet.width
        let frameHeight = sheet.height / frameCount
        guard frameWidth > 0, frameHeight > 0,
              frameWidth <= maxImageEdge, frameHeight <= maxImageEdge else {
            throw CapeParseError.invalidCursorEntry(
                AuraLocalizationContext.localized(zhHans: "动画帧尺寸无效", en: "Invalid animation frame dimensions")
            )
        }

        let scaleX = Double(frameWidth) / max(1.0, pointsWide)
        let scaleY = Double(frameHeight) / max(1.0, pointsHigh)
        let jiffies = UInt32(max(1, Int((frameDuration * 60.0).rounded())))

        var frameCurChunks: [Data] = []
        frameCurChunks.reserveCapacity(frameCount)
        for index in 0..<frameCount {
            let cropRect = CGRect(x: 0, y: index * frameHeight, width: frameWidth, height: frameHeight)
            guard let frameImage = sheet.cropping(to: cropRect) else {
                throw CapeParseError.invalidCursorEntry(
                    AuraLocalizationContext.localized(
                        zhHans: "切分动画第 \(index + 1) 帧失败",
                        en: "Failed to slice animation frame \(index + 1)"
                    )
                )
            }
            let cur = try encodeMultiSizeCur(
                images: [frameImage],
                pointsWide: Double(frameWidth),
                pointsHigh: Double(frameHeight),
                hotX: hotX * scaleX,
                hotY: hotY * scaleY
            )
            frameCurChunks.append(cur)
        }

        var framPayload = Data("fram".utf8)
        for cur in frameCurChunks {
            framPayload.append(contentsOf: "icon".utf8)
            appendUInt32LE(&framPayload, UInt32(cur.count))
            framPayload.append(cur)
            if cur.count % 2 == 1 {
                framPayload.append(0)
            }
        }

        var anih = Data()
        appendUInt32LE(&anih, 36)
        appendUInt32LE(&anih, UInt32(frameCount))
        appendUInt32LE(&anih, UInt32(frameCount))
        appendUInt32LE(&anih, 0)
        appendUInt32LE(&anih, 0)
        appendUInt32LE(&anih, 0)
        appendUInt32LE(&anih, 1)
        appendUInt32LE(&anih, jiffies)
        appendUInt32LE(&anih, 1)

        var rate = Data()
        for _ in 0..<frameCount {
            appendUInt32LE(&rate, jiffies)
        }

        var aconBody = Data("ACON".utf8)
        aconBody.append(contentsOf: "anih".utf8)
        appendUInt32LE(&aconBody, UInt32(anih.count))
        aconBody.append(anih)

        aconBody.append(contentsOf: "rate".utf8)
        appendUInt32LE(&aconBody, UInt32(rate.count))
        aconBody.append(rate)

        aconBody.append(contentsOf: "LIST".utf8)
        appendUInt32LE(&aconBody, UInt32(framPayload.count))
        aconBody.append(framPayload)

        var riff = Data("RIFF".utf8)
        appendUInt32LE(&riff, UInt32(aconBody.count))
        riff.append(aconBody)
        return riff
    }

    static func pngData(from image: CGImage) -> Data? {
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }
        return mutableData as Data
    }

    private static func appendUInt16LE(_ data: inout Data, _ value: UInt16) {
        var le = value.littleEndian
        data.append(Data(bytes: &le, count: 2))
    }

    private static func appendUInt32LE(_ data: inout Data, _ value: UInt32) {
        var le = value.littleEndian
        data.append(Data(bytes: &le, count: 4))
    }
}

public enum CapeExporter {
    public static func export(
        capeName: String,
        author: String = "AuraCursor",
        identifier: String? = nil,
        roles: [CapeExportRoleInput]
    ) throws -> Data {
        guard !roles.isEmpty else {
            throw CapeParseError.noValidCursors
        }

        var cursorsDict: [String: Any] = [:]
        for item in roles {
            guard let key = item.role.cgsKeySpec?.primary else { continue }
            let pngs = item.representations.compactMap { CapeParser.pngData(from: $0) }
            guard !pngs.isEmpty else { continue }

            cursorsDict[key] = [
                "FrameCount": max(1, item.frameCount),
                "FrameDuration": item.frameCount > 1 ? max(0.01, item.frameDuration) : 0.0,
                "HotSpotX": Double(item.hotspot.x),
                "HotSpotY": Double(item.hotspot.y),
                "PointsWide": Double(max(1, item.pointsWidth)),
                "PointsHigh": Double(max(1, item.pointsHeight)),
                "Representations": pngs
            ] as [String: Any]
        }

        guard !cursorsDict.isEmpty else {
            throw CapeParseError.noValidCursors
        }

        let safeIdentifier = identifier ?? "com.auracursor.cape.\(UUID().uuidString.lowercased())"
        let root: [String: Any] = [
            "Author": author,
            "CapeName": capeName,
            "CapeVersion": 1.0,
            "Cloud": false,
            "Cursors": cursorsDict,
            "HiDPI": true,
            "Identifier": safeIdentifier,
            "MinimumVersion": 2.0,
            "Version": 2.0
        ]

        return try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }
}
