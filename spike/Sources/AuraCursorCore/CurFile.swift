import CoreGraphics
import Foundation
import ImageIO

public enum CurParseError: Error, LocalizedError, Equatable {
    case fileTooLarge(Int)
    case empty
    case notCursor
    case tooManyEntries(Int)
    case invalidDirectory
    case invalidEntry(String)
    case imageTooLarge(width: Int, height: Int)
    case unsupportedImage(String)
    case imageDecodeFailed

    public var errorDescription: String? {
        switch self {
        case .fileTooLarge(let bytes):
            return AuraLocalizationContext.localized(
                zhHans: "光标文件超过 10 MB 限制（\(bytes) 字节）",
                en: "Cursor file exceeds the 10 MB limit (\(bytes) bytes)"
            )
        case .empty:
            return AuraLocalizationContext.localized(zhHans: "文件为空", en: "File is empty")
        case .notCursor:
            return AuraLocalizationContext.localized(
                zhHans: "这不是有效的 Windows 光标文件",
                en: "Not a valid Windows cursor file"
            )
        case .tooManyEntries(let count):
            return AuraLocalizationContext.localized(
                zhHans: "光标条目过多（\(count)）",
                en: "Too many cursor entries (\(count))"
            )
        case .invalidDirectory:
            return AuraLocalizationContext.localized(
                zhHans: "光标目录损坏或长度字段不正确",
                en: "Cursor directory is corrupted or has an invalid length field"
            )
        case .invalidEntry(let reason):
            return AuraLocalizationContext.localized(
                zhHans: "光标条目损坏：\(reason)",
                en: "Corrupted cursor entry: \(reason)"
            )
        case .imageTooLarge(let width, let height):
            return AuraLocalizationContext.localized(
                zhHans: "光标图像超过 1024 px 限制（\(width)×\(height)）",
                en: "Cursor image exceeds the 1024 px limit (\(width)×\(height))"
            )
        case .unsupportedImage(let reason):
            return AuraLocalizationContext.localized(
                zhHans: "暂不支持这种光标图像：\(reason)",
                en: "Unsupported cursor image: \(reason)"
            )
        case .imageDecodeFailed:
            return AuraLocalizationContext.localized(
                zhHans: "无法解码光标图像",
                en: "Failed to decode cursor image"
            )
        }
    }
}

public struct CurImage {
    public let image: CGImage
    public let width: Int
    public let height: Int
    public let hotspot: CGPoint
    public let needsCalibration: Bool
    public let bitsPerPixel: Int

    public init(
        image: CGImage,
        width: Int,
        height: Int,
        hotspot: CGPoint,
        needsCalibration: Bool,
        bitsPerPixel: Int
    ) {
        self.image = image
        self.width = width
        self.height = height
        self.hotspot = hotspot
        self.needsCalibration = needsCalibration
        self.bitsPerPixel = bitsPerPixel
    }
}

public struct CurMultiScaleRepresentations {
    public let base: CurImage
    public let nativeAdditionalImages: [CGImage]
    public let hasNativeMultiScale: Bool
}

public struct CurFile {
    public let images: [CurImage]

    public var primary: CurImage {
        images.max { lhs, rhs in
            lhs.width * lhs.height < rhs.width * rhs.height
        } ?? images[0]
    }

    /// 为多尺寸 `.cur` 组装逻辑 1x 基准图与原生 2x / 3x 附加位图切片。
    public func multiScaleRepresentations() -> CurMultiScaleRepresentations {
        guard images.count > 1 else {
            return CurMultiScaleRepresentations(base: primary, nativeAdditionalImages: [], hasNativeMultiScale: false)
        }

        // 按尺寸去重，同尺寸优先保留更高色深
        var bestBySize: [String: CurImage] = [:]
        for img in images {
            let key = "\(img.width)x\(img.height)"
            if let existing = bestBySize[key] {
                if img.bitsPerPixel > existing.bitsPerPixel {
                    bestBySize[key] = img
                }
            } else {
                bestBySize[key] = img
            }
        }
        let sorted = bestBySize.values.sorted { lhs, rhs in
            lhs.width * lhs.height < rhs.width * rhs.height
        }

        // 优先寻找成倍关系（如 32x32 + 64x64 [+ 96x96]），选取边长 <= 64 的最大基准图
        var chosenBase: CurImage?
        var chosenExtras: [CGImage] = []
        for candidate in sorted.reversed() where max(candidate.width, candidate.height) <= 64 {
            let match2x = sorted.first {
                abs($0.width - candidate.width * 2) <= 2 && abs($0.height - candidate.height * 2) <= 2
            }
            let match3x = sorted.first {
                abs($0.width - candidate.width * 3) <= 3 && abs($0.height - candidate.height * 3) <= 3
            }
            if let match2x {
                chosenBase = candidate
                chosenExtras = [match2x.image] + (match3x.map { [$0.image] } ?? [])
                break
            }
        }

        if let chosenBase {
            return CurMultiScaleRepresentations(
                base: chosenBase,
                nativeAdditionalImages: chosenExtras,
                hasNativeMultiScale: true
            )
        }

        return CurMultiScaleRepresentations(base: primary, nativeAdditionalImages: [], hasNativeMultiScale: false)
    }

    init(images: [CurImage]) {
        precondition(!images.isEmpty, "CurFile requires at least one image")
        self.images = images
    }
}

public enum CurParser {
    public static let maxFileSize = 10 * 1024 * 1024
    public static let maxImageEdge = 1024
    public static let maxEntries = 256

    public static func parse(_ data: Data) throws -> CurFile {
        guard !data.isEmpty else { throw CurParseError.empty }
        guard data.count <= maxFileSize else {
            throw CurParseError.fileTooLarge(data.count)
        }

        var reader = ByteReader(data: data)
        let reserved = try reader.readUInt16()
        let type = try reader.readUInt16()
        let count = try reader.readUInt16()
        guard reserved == 0, type == 2 else { throw CurParseError.notCursor }
        guard count > 0 else { throw CurParseError.empty }
        guard count <= maxEntries else { throw CurParseError.tooManyEntries(Int(count)) }

        let directoryEnd = 6 + Int(count) * 16
        guard directoryEnd <= data.count else { throw CurParseError.invalidDirectory }

        var entries: [Entry] = []
        entries.reserveCapacity(Int(count))
        for _ in 0..<Int(count) {
            _ = try reader.readUInt8() // width, 0 means 256
            _ = try reader.readUInt8() // height, 0 means 256
            _ = try reader.readUInt8() // color count
            _ = try reader.readUInt8() // reserved
            let hotspotX = Int(try reader.readUInt16())
            let hotspotY = Int(try reader.readUInt16())
            let byteCount = Int(try reader.readUInt32())
            let imageOffset = Int(try reader.readUInt32())

            guard byteCount > 0,
                  imageOffset >= directoryEnd,
                  imageOffset <= data.count,
                  byteCount <= data.count - imageOffset else {
                throw CurParseError.invalidEntry(
                    AuraLocalizationContext.localized(
                        zhHans: "图像偏移或长度越界",
                        en: "Image offset or length out of bounds"
                    )
                )
            }
            entries.append(Entry(
                hotspotX: hotspotX,
                hotspotY: hotspotY,
                data: data.subdata(in: imageOffset..<(imageOffset + byteCount))
            ))
        }

        return CurFile(images: try entries.map { try decodeEntry($0) })
    }

    private struct Entry {
        let hotspotX: Int
        let hotspotY: Int
        let data: Data
    }

    private struct DecodedImage {
        let image: CGImage
        let bitsPerPixel: Int
    }

    private static func decodeEntry(_ entry: Entry) throws -> CurImage {
        let decoded = try decodeImage(entry.data)
        let width = decoded.image.width
        let height = decoded.image.height
        guard width > 0, height > 0 else { throw CurParseError.imageDecodeFailed }
        guard width <= maxImageEdge, height <= maxImageEdge else {
            throw CurParseError.imageTooLarge(width: width, height: height)
        }

        let inBounds = entry.hotspotX >= 0
            && entry.hotspotY >= 0
            && entry.hotspotX < width
            && entry.hotspotY < height
        let hotspot = inBounds
            ? CGPoint(x: entry.hotspotX, y: entry.hotspotY)
            : CGPoint(x: width / 2, y: height / 2)

        return CurImage(
            image: decoded.image,
            width: width,
            height: height,
            hotspot: hotspot,
            needsCalibration: !inBounds,
            bitsPerPixel: decoded.bitsPerPixel
        )
    }

    private static func decodeImage(_ data: Data) throws -> DecodedImage {
        if isPNG(data) {
            return try decodePNG(data)
        }
        return try decodeDIB(data)
    }

    private static func isPNG(_ data: Data) -> Bool {
        guard data.count >= 8 else { return false }
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        for (index, byte) in signature.enumerated() where data[data.startIndex + index] != byte {
            return false
        }
        return true
    }

    private static func decodePNG(_ data: Data) throws -> DecodedImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw CurParseError.imageDecodeFailed
        }
        return DecodedImage(image: image, bitsPerPixel: 32)
    }

    private static func decodeDIB(_ data: Data) throws -> DecodedImage {
        var reader = ByteReader(data: data)
        let headerSize = Int(try reader.readUInt32())
        guard headerSize >= 40, headerSize <= data.count else {
            throw CurParseError.invalidEntry(
                AuraLocalizationContext.localized(
                    zhHans: "BITMAPINFOHEADER 长度无效",
                    en: "Invalid BITMAPINFOHEADER size"
                )
            )
        }

        let rawWidth = try reader.readInt32()
        let rawHeight = try reader.readInt32()
        let planes = try reader.readUInt16()
        let bitCount = Int(try reader.readUInt16())
        let compression = try reader.readUInt32()
        _ = try reader.readUInt32() // biSizeImage
        _ = try reader.readInt32() // x pixels per meter
        _ = try reader.readInt32() // y pixels per meter
        let colorsUsed = try reader.readUInt32()
        _ = try reader.readUInt32() // important colors

        guard rawWidth > 0, rawHeight != 0, planes == 1, compression == 0 else {
            throw CurParseError.unsupportedImage(
                AuraLocalizationContext.localized(
                    zhHans: "只支持未压缩的 DIB 光标",
                    en: "Only uncompressed DIB cursors are supported"
                )
            )
        }

        let width = Int(rawWidth)
        let absoluteHeight = abs(Int(rawHeight))
        let topDown = rawHeight < 0
        let height = absoluteHeight >= 2 ? absoluteHeight / 2 : absoluteHeight
        guard width > 0, height > 0 else {
            throw CurParseError.invalidEntry(
                AuraLocalizationContext.localized(
                    zhHans: "图像尺寸无效",
                    en: "Invalid image dimensions"
                )
            )
        }
        guard width <= maxImageEdge, height <= maxImageEdge else {
            throw CurParseError.imageTooLarge(width: width, height: height)
        }
        guard [1, 4, 8, 24, 32].contains(bitCount) else {
            throw CurParseError.unsupportedImage("\(bitCount) bpp")
        }

        var palette: [(r: UInt8, g: UInt8, b: UInt8)] = []
        if bitCount <= 8 {
            let paletteCount = colorsUsed == 0 ? (1 << bitCount) : Int(colorsUsed)
            guard paletteCount > 0, paletteCount <= 256 else {
                throw CurParseError.invalidEntry(
                    AuraLocalizationContext.localized(
                        zhHans: "调色板长度无效",
                        en: "Invalid color palette length"
                    )
                )
            }
            let paletteBytes = paletteCount * 4
            guard headerSize + paletteBytes <= data.count else {
                throw CurParseError.invalidEntry(
                    AuraLocalizationContext.localized(
                        zhHans: "调色板被截断",
                        en: "Truncated color palette"
                    )
                )
            }
            palette.reserveCapacity(paletteCount)
            for index in 0..<paletteCount {
                let base = headerSize + index * 4
                let b = data[data.startIndex + base]
                let g = data[data.startIndex + base + 1]
                let r = data[data.startIndex + base + 2]
                palette.append((r, g, b))
            }
        }

        let pixelOffset = headerSize + palette.count * 4
        let xorStride = ((width * bitCount + 31) / 32) * 4
        let andStride = ((width + 31) / 32) * 4
        let xorSize = xorStride * height
        let hasAndMask = absoluteHeight >= height * 2
        let andSize = hasAndMask ? andStride * height : 0
        guard pixelOffset <= data.count,
              xorSize <= data.count - pixelOffset,
              andSize <= data.count - pixelOffset - xorSize else {
            throw CurParseError.invalidEntry(
                AuraLocalizationContext.localized(
                    zhHans: "像素数据被截断",
                    en: "Truncated pixel data"
                )
            )
        }

        var hasUsefulAlpha = false
        if bitCount == 32 {
            for row in 0..<height {
                let sourceRow = topDown ? row : height - 1 - row
                let rowStart = pixelOffset + sourceRow * xorStride
                for x in 0..<width where data[data.startIndex + rowStart + x * 4 + 3] != 0 {
                    hasUsefulAlpha = true
                    break
                }
                if hasUsefulAlpha { break }
            }
        }

        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for row in 0..<height {
            let sourceRow = topDown ? row : height - 1 - row
            let xorRow = pixelOffset + sourceRow * xorStride
            let andRow = pixelOffset + xorSize + sourceRow * andStride

            for x in 0..<width {
                let destination = (row * width + x) * 4
                var r: UInt8 = 0
                var g: UInt8 = 0
                var b: UInt8 = 0
                var a: UInt8 = 255

                switch bitCount {
                case 32:
                    let base = xorRow + x * 4
                    b = data[data.startIndex + base]
                    g = data[data.startIndex + base + 1]
                    r = data[data.startIndex + base + 2]
                    a = data[data.startIndex + base + 3]
                    if !hasUsefulAlpha {
                        a = hasAndMask && andMaskTransparent(data: data, row: andRow, x: x) ? 0 : 255
                    }
                case 24:
                    let base = xorRow + x * 3
                    b = data[data.startIndex + base]
                    g = data[data.startIndex + base + 1]
                    r = data[data.startIndex + base + 2]
                    a = hasAndMask && andMaskTransparent(data: data, row: andRow, x: x) ? 0 : 255
                case 8, 4, 1:
                    let index: Int
                    switch bitCount {
                    case 8:
                        index = Int(data[data.startIndex + xorRow + x])
                    case 4:
                        let byte = data[data.startIndex + xorRow + x / 2]
                        index = x % 2 == 0 ? Int(byte >> 4) : Int(byte & 0x0F)
                    default:
                        let byte = data[data.startIndex + xorRow + x / 8]
                        index = Int((byte >> (7 - (x % 8))) & 1)
                    }
                    guard index < palette.count else {
                        throw CurParseError.invalidEntry(
                            AuraLocalizationContext.localized(
                                zhHans: "调色板索引越界",
                                en: "Color palette index out of bounds"
                            )
                        )
                    }
                    let color = palette[index]
                    r = color.r
                    g = color.g
                    b = color.b
                    a = hasAndMask && andMaskTransparent(data: data, row: andRow, x: x) ? 0 : 255
                default:
                    throw CurParseError.unsupportedImage("\(bitCount) bpp")
                }

                if a < 255 {
                    // Keep straight alpha; CGS expects the same layout as ImageIO
                    // PNG images (RGBA, unpremultiplied).
                }

                rgba[destination] = r
                rgba[destination + 1] = g
                rgba[destination + 2] = b
                rgba[destination + 3] = a
            }
        }

        return DecodedImage(
            image: try makeCGImage(width: width, height: height, rgba: rgba),
            bitsPerPixel: bitCount
        )
    }

    private static func andMaskTransparent(data: Data, row: Int, x: Int) -> Bool {
        let byte = data[data.startIndex + row + x / 8]
        return ((byte >> (7 - (x % 8))) & 1) == 1
    }

    private static func makeCGImage(width: Int, height: Int, rgba: [UInt8]) throws -> CGImage {
        // CGS misreads premultiplied/BGRA variants on macOS 15; ImageIO PNG
        // images are straight RGBA, and the same layout applies to CGS.
        guard let provider = CGDataProvider(data: Data(rgba) as CFData) else {
            throw CurParseError.imageDecodeFailed
        }
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
        guard let image = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) else {
            throw CurParseError.imageDecodeFailed
        }
        return image
    }
}

private struct ByteReader {
    let data: Data
    private(set) var offset = 0

    var remaining: Int {
        data.count - offset
    }

    mutating func readUInt8() throws -> UInt8 {
        guard offset < data.count else {
            throw CurParseError.invalidEntry(
                AuraLocalizationContext.localized(
                    zhHans: "数据被截断",
                    en: "Unexpected end of data"
                )
            )
        }
        let value = data[data.startIndex + offset]
        offset += 1
        return value
    }

    mutating func readUInt16() throws -> UInt16 {
        let bytes = try readBytes(2)
        return UInt16(bytes[bytes.startIndex])
            | (UInt16(bytes[bytes.startIndex + 1]) << 8)
    }

    mutating func readUInt32() throws -> UInt32 {
        let bytes = try readBytes(4)
        return UInt32(bytes[bytes.startIndex])
            | (UInt32(bytes[bytes.startIndex + 1]) << 8)
            | (UInt32(bytes[bytes.startIndex + 2]) << 16)
            | (UInt32(bytes[bytes.startIndex + 3]) << 24)
    }

    mutating func readInt32() throws -> Int32 {
        Int32(bitPattern: try readUInt32())
    }

    mutating func readBytes(_ count: Int) throws -> Data {
        guard count >= 0, count <= remaining else {
            throw CurParseError.invalidEntry(
                AuraLocalizationContext.localized(
                    zhHans: "数据被截断",
                    en: "Unexpected end of data"
                )
            )
        }
        let start = data.startIndex + offset
        offset += count
        return Data(data[start..<(start + count)])
    }
}
