import CoreGraphics
import Foundation

public enum AniParseError: Error, LocalizedError, Equatable {
    case fileTooLarge(Int)
    case empty
    case notAni
    case truncated(String)
    case invalidHeader(String)
    case noFrames
    case tooManyFrames(Int)
    case tooManySteps(Int)
    case invalidSequence(String)
    case invalidRate(String)
    case imageDecodeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .fileTooLarge(let bytes):
            return AuraLocalizationContext.localized(
                zhHans: "动画光标超过 10 MB 限制（\(bytes) 字节）",
                en: "Animated cursor exceeds the 10 MB limit (\(bytes) bytes)"
            )
        case .empty:
            return AuraLocalizationContext.localized(zhHans: "文件为空", en: "File is empty")
        case .notAni:
            return AuraLocalizationContext.localized(
                zhHans: "这不是有效的 Windows 动画光标（需要 RIFF/ACON 格式）",
                en: "Not a valid Windows animated cursor (RIFF/ACON format required)"
            )
        case .truncated(let context):
            return AuraLocalizationContext.localized(
                zhHans: "动画光标数据被截断：\(context)",
                en: "Animated cursor data is truncated: \(context)"
            )
        case .invalidHeader(let reason):
            return AuraLocalizationContext.localized(
                zhHans: "动画光标头损坏：\(reason)",
                en: "Corrupted animated cursor header: \(reason)"
            )
        case .noFrames:
            return AuraLocalizationContext.localized(
                zhHans: "动画光标没有可用帧",
                en: "Animated cursor contains no usable frames"
            )
        case .tooManyFrames(let count):
            return AuraLocalizationContext.localized(
                zhHans: "动画帧数过多（\(count)，上限 \(AniParser.maxFrames)）",
                en: "Too many animation frames (\(count); limit is \(AniParser.maxFrames))"
            )
        case .tooManySteps(let count):
            return AuraLocalizationContext.localized(
                zhHans: "动画步数过多（\(count)，上限 \(AniParser.maxSteps)）",
                en: "Too many animation steps (\(count); limit is \(AniParser.maxSteps))"
            )
        case .invalidSequence(let reason):
            return AuraLocalizationContext.localized(
                zhHans: "播放序列无效：\(reason)",
                en: "Invalid animation sequence: \(reason)"
            )
        case .invalidRate(let reason):
            return AuraLocalizationContext.localized(
                zhHans: "帧延迟无效：\(reason)",
                en: "Invalid frame rate: \(reason)"
            )
        case .imageDecodeFailed(let reason):
            return AuraLocalizationContext.localized(
                zhHans: "无法解码动画帧：\(reason)",
                en: "Failed to decode animation frame: \(reason)"
            )
        }
    }
}

public struct AniFrame {
    public let image: CGImage
    public let hotspot: CGPoint
    public let hotspotFromFile: Bool
    public let delay: TimeInterval

    public var width: Int { image.width }
    public var height: Int { image.height }
}

public struct AniFile {
    public let frames: [AniFrame]
    public let sequence: [Int]
    public let rateJiffies: [Int]
    public let usesDefaultRate: Bool
    public let usesFallbackRate: Bool
    public let hotspotsDiffer: Bool
    public let hasMixedSizes: Bool
    public let hotspot: CGPoint
    public let needsCalibration: Bool

    public var frameCount: Int { frames.count }
    public var width: Int { frames[0].width }
    public var height: Int { frames[0].height }
    public var totalDuration: TimeInterval { frames.reduce(0) { $0 + $1.delay } }
    public var primary: AniFrame { frames[0] }

    public static let minSpeed: Double = 0.25
    public static let maxSpeed: Double = 4.0
    public static let speedPresets: [Double] = [0.5, 0.75, 1.0, 1.5, 2.0]

    public static func clampedSpeed(_ speed: Double) -> Double {
        guard speed.isFinite, speed > 0 else { return 1.0 }
        return min(max(speed, minSpeed), maxSpeed)
    }

    public func effectiveTotalDuration(speedMultiplier: Double = 1.0) -> TimeInterval {
        totalDuration / Self.clampedSpeed(speedMultiplier)
    }

    public func makeSpriteSheet(
        maxFrames: Int = AniParser.maxFrames,
        speedMultiplier: Double = 1.0
    ) throws
        -> (image: CGImage, frameCount: Int, frameDuration: TimeInterval) {
        let speed = Self.clampedSpeed(speedMultiplier)
        let resampled = Self.resample(
            delays: frames.map(\.delay),
            maxFrames: maxFrames
        )
        let width = frames[0].width
        let height = frames[0].height
        let count = resampled.indices.count
        guard count > 0, width > 0, height > 0,
              height <= Int.max / count else {
            throw AniParseError.imageDecodeFailed(
                AuraLocalizationContext.localized(zhHans: "帧尺寸无效", en: "Invalid frame dimensions")
            )
        }

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height * count,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw AniParseError.imageDecodeFailed(
                AuraLocalizationContext.localized(zhHans: "无法创建动画画布", en: "Failed to create animation canvas")
            )
        }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height * count))

        for (index, frameIndex) in resampled.indices.enumerated() {
            let image = frames[frameIndex].image
            let scale = min(
                CGFloat(width) / CGFloat(image.width),
                CGFloat(height) / CGFloat(image.height)
            )
            let drawWidth = CGFloat(image.width) * scale
            let drawHeight = CGFloat(image.height) * scale
            let drawRect = CGRect(
                x: (CGFloat(width) - drawWidth) / 2,
                y: CGFloat(count - 1 - index) * CGFloat(height) + (CGFloat(height) - drawHeight) / 2,
                width: drawWidth,
                height: drawHeight
            )
            context.draw(image, in: drawRect)
        }

        guard let sheet = context.makeImage() else {
            throw AniParseError.imageDecodeFailed(
                AuraLocalizationContext.localized(zhHans: "无法合成动画帧", en: "Failed to composite animation frames")
            )
        }
        let adjustedDuration = max(1.0 / 120.0, resampled.duration / speed)
        return (sheet, count, adjustedDuration)
    }

    private static func resample(
        delays: [TimeInterval],
        maxFrames: Int
    ) -> (indices: [Int], duration: TimeInterval) {
        guard delays.count > 1 else {
            return ([0], max(delays.first ?? 0.1, 0.01))
        }

        let ms = delays.map { max(1, Int(($0 * 1000).rounded())) }
        let total = ms.reduce(0, +)
        if ms.allSatisfy({ $0 == ms[0] }) {
            return (Array(0..<ms.count), Double(ms[0]) / 1000.0)
        }

        let quarterMean = max(1, total / ms.count / 4)
        let common = ms.reduce(0) { gcd($0, $1) }
        let tick = max(common, quarterMean)
        let budget = min(maxFrames, max(ms.count, total / tick))

        var allocations = ms.map { max(1, $0 * budget / total) }
        var allocated = allocations.reduce(0, +)
        while allocated > budget {
            guard let index = allocations.indices
                .filter({ allocations[$0] > 1 })
                .max(by: { allocations[$0] < allocations[$1] }) else { break }
            allocations[index] -= 1
            allocated -= 1
        }
        if allocated < budget {
            let order = ms.indices.sorted { lhs, rhs in
                let left = ms[lhs] * budget % total
                let right = ms[rhs] * budget % total
                return left == right ? lhs < rhs : left > right
            }
            var next = 0
            while allocated < budget {
                allocations[order[next % order.count]] += 1
                allocated += 1
                next += 1
            }
        }

        let indices = ms.indices.flatMap { Array(repeating: $0, count: allocations[$0]) }
        let duration = Double(total) / 1000.0 / Double(max(1, indices.count))
        return (indices, max(duration, 0.01))
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        var a = abs(a)
        var b = abs(b)
        while b != 0 {
            (a, b) = (b, a % b)
        }
        return a
    }
}

public enum AniParser {
    public static let maxFileSize = CurParser.maxFileSize
    public static let maxFrames = 500
    public static let maxSteps = 500
    public static let maxChunkDepth = 8

    public static func looksLikeANI(_ data: Data) -> Bool {
        guard data.count >= 12 else { return false }
        return fourCC(data, at: 0) == "RIFF" && fourCC(data, at: 8) == "ACON"
    }

    public static func parse(_ data: Data) throws -> AniFile {
        guard !data.isEmpty else { throw AniParseError.empty }
        guard data.count <= maxFileSize else {
            throw AniParseError.fileTooLarge(data.count)
        }
        guard data.count >= 12,
              fourCC(data, at: 0) == "RIFF",
              fourCC(data, at: 8) == "ACON" else {
            throw AniParseError.notAni
        }

        let riffSize = try readUInt32(data, at: 4)
        guard riffSize >= 4, Int(riffSize) <= data.count - 8 else {
            throw AniParseError.truncated(
                AuraLocalizationContext.localized(zhHans: "RIFF 长度超出文件", en: "RIFF length exceeds file size")
            )
        }
        let end = 8 + Int(riffSize)

        var header: Header?
        var icons: [FrameSource] = []
        var rawSequenceData: Data?
        var rawRateData: Data?

        try walkChunks(data, range: 12..<end, depth: 0) { id, chunk in
            switch id {
            case "anih":
                guard header == nil else {
                    throw AniParseError.invalidHeader(
                        AuraLocalizationContext.localized(zhHans: "重复的 anih 块", en: "Duplicate anih chunk")
                    )
                }
                header = try parseHeader(chunk)
            case "rate":
                rawRateData = chunk
            case "seq ":
                rawSequenceData = chunk
            case "icon":
                guard let header else {
                    throw AniParseError.invalidHeader(
                        AuraLocalizationContext.localized(zhHans: "icon 块出现在 anih 之前", en: "icon chunk appeared before anih")
                    )
                }
                icons.append(try parseIcon(chunk, isInIco: header.isInIco))
            default:
                break
            }
        }

        guard let header else {
            throw AniParseError.invalidHeader(
                AuraLocalizationContext.localized(zhHans: "缺少 anih 块", en: "Missing anih chunk")
            )
        }
        guard !icons.isEmpty else { throw AniParseError.noFrames }
        guard icons.count >= header.numFrames else {
            throw AniParseError.invalidHeader(
                AuraLocalizationContext.localized(
                    zhHans: "anih 声明 \(header.numFrames) 帧，实际只有 \(icons.count) 帧",
                    en: "anih declares \(header.numFrames) frames, but only \(icons.count) found"
                )
            )
        }
        let frameIcons = Array(icons.prefix(header.numFrames))

        let rawRate = try rawRateData.map {
            try readUInt32Array($0, count: header.numSteps, context: "rate")
        }
        let rawSequence = try rawSequenceData.map {
            try readUInt32Array($0, count: header.numSteps, context: "seq ")
        }

        let resolvedRate: [Int]
        let usesDefaultRate: Bool
        let usesFallbackRate: Bool
        if let rawRate, rawRate.count == header.numSteps, rawRate.allSatisfy({ $0 > 0 }) {
            resolvedRate = rawRate
            usesDefaultRate = false
            usesFallbackRate = false
        } else if header.displayRate > 0 {
            resolvedRate = Array(repeating: header.displayRate, count: header.numSteps)
            usesDefaultRate = true
            usesFallbackRate = false
        } else {
            resolvedRate = Array(repeating: 6, count: header.numSteps)
            usesDefaultRate = true
            usesFallbackRate = true
        }

        let resolvedSequence: [Int]
        if let rawSequence, rawSequence.count == header.numSteps {
            resolvedSequence = rawSequence
        } else {
            resolvedSequence = (0..<header.numSteps).map { $0 % header.numFrames }
        }
        for index in resolvedSequence where index >= frameIcons.count {
            throw AniParseError.invalidSequence(
                AuraLocalizationContext.localized(
                    zhHans: "第 \(index) 帧超出范围（共 \(frameIcons.count) 帧）",
                    en: "Frame index \(index) out of range (\(frameIcons.count) total)"
                )
            )
        }

        let knownHotspot = frameIcons
            .first(where: { $0.hotspotFromFile })?
            .image.hotspot
        let fallbackHotspot = knownHotspot ?? CGPoint(
            x: frameIcons[0].image.width / 2,
            y: frameIcons[0].image.height / 2
        )

        let frames = resolvedSequence.enumerated().map { step, iconIndex -> AniFrame in
            let source = frameIcons[iconIndex]
            let hotspot = source.hotspotFromFile ? source.image.hotspot : fallbackHotspot
            let jiffies = max(1, resolvedRate[step])
            return AniFrame(
                image: source.image.image,
                hotspot: hotspot,
                hotspotFromFile: source.hotspotFromFile,
                delay: Double(jiffies) / 60.0
            )
        }

        let effectiveHotspot = frames[0].hotspotFromFile
            ? frames[0].hotspot
            : fallbackHotspot
        let hotspotsDiffer = Set(frames.map {
            "\(Int($0.hotspot.x)),\(Int($0.hotspot.y))"
        }).count > 1
        let hasMixedSizes = Set(frames.map { "\($0.width)x\($0.height)" }).count > 1

        return AniFile(
            frames: frames,
            sequence: resolvedSequence,
            rateJiffies: resolvedRate,
            usesDefaultRate: usesDefaultRate,
            usesFallbackRate: usesFallbackRate,
            hotspotsDiffer: hotspotsDiffer,
            hasMixedSizes: hasMixedSizes,
            hotspot: effectiveHotspot,
            needsCalibration: !frames[0].hotspotFromFile
        )
    }

    private struct Header {
        let numFrames: Int
        let numSteps: Int
        let displayRate: Int
        let isInIco: Bool
    }

    private struct FrameSource {
        let image: CurImage
        let hotspotFromFile: Bool
    }

    private static func parseHeader(_ chunk: Data) throws -> Header {
        let base: Int
        if chunk.count >= 36, try readUInt32(chunk, at: 0) == 36 {
            base = 4
        } else {
            base = 0
        }
        guard chunk.count >= base + 32 else {
            throw AniParseError.truncated(
                AuraLocalizationContext.localized(zhHans: "anih 块", en: "anih chunk")
            )
        }

        let numFrames = Int(try readUInt32(chunk, at: base))
        let numSteps = Int(try readUInt32(chunk, at: base + 4))
        let displayRate = Int(try readUInt32(chunk, at: base + 24))
        let flags = try readUInt32(chunk, at: base + 28)

        guard numFrames > 0 else { throw AniParseError.noFrames }
        guard numFrames <= maxFrames else {
            throw AniParseError.tooManyFrames(numFrames)
        }
        guard numSteps > 0 else {
            throw AniParseError.invalidHeader(
                AuraLocalizationContext.localized(zhHans: "步数为 0", en: "Step count is 0")
            )
        }
        guard numSteps <= maxSteps else {
            throw AniParseError.tooManySteps(numSteps)
        }

        return Header(
            numFrames: numFrames,
            numSteps: numSteps,
            displayRate: displayRate,
            isInIco: flags & 1 == 1
        )
    }

    private static func parseIcon(_ chunk: Data, isInIco: Bool) throws -> FrameSource {
        if isInIco {
            if let source = parseCursorIcon(chunk) {
                return source
            }
            var rewritten = chunk
            if rewritten.count >= 4,
               rewritten[0] == 0,
               rewritten[1] == 0,
               rewritten[2] == 1,
               rewritten[3] == 0 {
                rewritten[2] = 2
            }
            guard let file = try? CurParser.parse(rewritten) else {
                throw AniParseError.imageDecodeFailed(
                    AuraLocalizationContext.localized(
                        zhHans: "icon 块既不是 CUR 也不是 ICO",
                        en: "icon chunk is neither CUR nor ICO"
                    )
                )
            }
            return FrameSource(image: file.primary, hotspotFromFile: false)
        }

        let wrapped = wrapDIB(chunk)
        guard let file = try? CurParser.parse(wrapped) else {
            if let file = try? CurParser.parse(chunk) {
                return FrameSource(image: file.primary, hotspotFromFile: false)
            }
            throw AniParseError.imageDecodeFailed(
                AuraLocalizationContext.localized(zhHans: "DIB 帧无法解码", en: "Unable to decode DIB frame")
            )
        }
        return FrameSource(image: file.primary, hotspotFromFile: false)
    }

    private static func parseCursorIcon(_ data: Data) -> FrameSource? {
        guard let file = try? CurParser.parse(data) else { return nil }
        let image = file.primary
        return FrameSource(image: image, hotspotFromFile: !image.needsCalibration)
    }

    private static func wrapDIB(_ dib: Data) -> Data {
        var data = Data([0, 0, 2, 0, 1, 0])
        data.append(contentsOf: [0, 0, 0, 0, 0, 0, 0, 0])
        data.append(contentsOf: littleEndian(UInt32(dib.count)))
        data.append(contentsOf: littleEndian(UInt32(22)))
        data.append(dib)
        return data
    }

    private static func readUInt32Array(
        _ data: Data,
        count: Int,
        context: String
    ) throws -> [Int] {
        guard count >= 0, data.count >= count * 4 else {
            throw AniParseError.truncated(
                AuraLocalizationContext.localized(
                    zhHans: "\(context) 块长度不足",
                    en: "\(context) chunk is too short"
                )
            )
        }
        return try (0..<count).map { Int(try readUInt32(data, at: $0 * 4)) }
    }

    private static func walkChunks(
        _ data: Data,
        range: Range<Int>,
        depth: Int,
        handle: (String, Data) throws -> Void
    ) throws {
        guard depth <= maxChunkDepth else {
            throw AniParseError.invalidHeader(
                AuraLocalizationContext.localized(zhHans: "LIST 嵌套过深", en: "LIST nesting is too deep")
            )
        }
        var offset = range.lowerBound
        while offset < range.upperBound {
            guard range.upperBound - offset >= 8 else {
                throw AniParseError.truncated(
                    AuraLocalizationContext.localized(zhHans: "块头不完整", en: "Incomplete chunk header")
                )
            }
            let id = fourCC(data, at: offset)
            let size = Int(try readUInt32(data, at: offset + 4))
            let dataStart = offset + 8
            guard size >= 0, size <= range.upperBound - dataStart else {
                throw AniParseError.truncated(
                    AuraLocalizationContext.localized(
                        zhHans: "\(id) 块长度超出文件",
                        en: "\(id) chunk length exceeds file bounds"
                    )
                )
            }
            let dataEnd = dataStart + size

            if id == "LIST" {
                guard size >= 4 else {
                    throw AniParseError.truncated(
                        AuraLocalizationContext.localized(
                            zhHans: "LIST 块缺少类型",
                            en: "LIST chunk is missing its type identifier"
                        )
                    )
                }
                try walkChunks(
                    data,
                    range: (dataStart + 4)..<dataEnd,
                    depth: depth + 1,
                    handle: handle
                )
            } else {
                try handle(id, data.subdata(in: dataStart..<dataEnd))
            }

            offset = dataEnd
            if size % 2 == 1, offset < range.upperBound {
                offset += 1
            }
        }
    }

    private static func fourCC(_ data: Data, at offset: Int) -> String {
        guard offset >= 0, offset + 4 <= data.count else { return "" }
        let start = data.startIndex + offset
        return String(decoding: data[start..<(start + 4)], as: UTF8.self)
    }

    private static func readUInt32(_ data: Data, at offset: Int) throws -> UInt32 {
        guard offset >= 0, offset + 4 <= data.count else {
            throw AniParseError.truncated(
                AuraLocalizationContext.localized(zhHans: "读取 32 位整数", en: "reading 32-bit integer")
            )
        }
        let start = data.startIndex + offset
        return UInt32(data[start])
            | (UInt32(data[start + 1]) << 8)
            | (UInt32(data[start + 2]) << 16)
            | (UInt32(data[start + 3]) << 24)
    }

    private static func littleEndian(_ value: UInt32) -> [UInt8] {
        [
            UInt8(value & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 24) & 0xFF)
        ]
    }
}

/// macOS WindowServer `CGSRegisterCursorWithImages` 对动画光标存在 24 帧硬上限（>=25 帧固定返回 `CGError 1000`）。
/// 该工具在 CGS 注册与系统快照恢复边界将超过 24 帧的纵向 sprite strip 等距重采样至 24 帧，并按比例放大单帧时长以保持总旋转周期恒定。
public enum CGSAnimationClamper {
    public static let maxRegisteredFrames: Int = 24

    public static func effectiveRegisteredFrameCount(_ frameCount: UInt) -> UInt {
        guard frameCount > 0 else { return 1 }
        return min(frameCount, UInt(maxRegisteredFrames))
    }

    public static func clampVerticalStrips(
        images: [CGImage],
        frameCount: UInt,
        frameDuration: CGFloat
    ) -> (images: [CGImage], frameCount: UInt, frameDuration: CGFloat) {
        let limit = UInt(maxRegisteredFrames)
        guard frameCount > limit, !images.isEmpty else {
            return (images, frameCount, frameDuration)
        }

        let srcFrames = Int(frameCount)
        let dstFrames = maxRegisteredFrames
        var resampledImages: [CGImage] = []
        resampledImages.reserveCapacity(images.count)

        for image in images {
            guard srcFrames > 0,
                  image.width > 0,
                  image.height >= srcFrames,
                  image.height % srcFrames == 0,
                  let stripped = resampleStrip(image, sourceFrames: srcFrames, targetFrames: dstFrames) else {
                return (images, frameCount, frameDuration)
            }
            resampledImages.append(stripped)
        }

        let adjustedDuration = frameDuration * CGFloat(frameCount) / CGFloat(limit)
        return (resampledImages, limit, adjustedDuration)
    }

    private static func resampleStrip(
        _ image: CGImage,
        sourceFrames: Int,
        targetFrames: Int
    ) -> CGImage? {
        let frameWidth = image.width
        let frameHeight = image.height / sourceFrames
        let outputHeight = frameHeight * targetFrames
        let colorSpace = (image.colorSpace?.model == .rgb ? image.colorSpace : nil) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: frameWidth,
            height: outputHeight,
            bitsPerComponent: 8,
            bytesPerRow: frameWidth * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .none

        for dstIndex in 0..<targetFrames {
            let srcIndex = min(sourceFrames - 1, (dstIndex * sourceFrames) / targetFrames)
            // CGImage.cropping 使用左上角原点（帧 0 位于 y = 0）
            let cropRect = CGRect(
                x: 0,
                y: srcIndex * frameHeight,
                width: frameWidth,
                height: frameHeight
            )
            guard let subImage = image.cropping(to: cropRect) else { return nil }
            // CGContext.draw 使用左下角原点，将帧 0 绘制在顶部以保持纵向 strip 顺序一致
            let dstY = outputHeight - (dstIndex + 1) * frameHeight
            context.draw(
                subImage,
                in: CGRect(x: 0, y: dstY, width: frameWidth, height: frameHeight)
            )
        }
        return context.makeImage()
    }
}
