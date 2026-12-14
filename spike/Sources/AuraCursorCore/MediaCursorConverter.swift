import CoreGraphics
import Foundation
import ImageIO

public enum MediaConvertError: Error, LocalizedError, Equatable {
    case empty
    case fileTooLarge(Int)
    case unsupportedMedia
    case tooManyFrames(Int)
    case imageTooLarge(width: Int, height: Int)
    case decodeFailed
    case encodedOutputTooLarge(Int)

    public var errorDescription: String? {
        switch self {
        case .empty:
            return AuraLocalizationContext.localized(zhHans: "图片文件为空", en: "Image file is empty")
        case .fileTooLarge(let bytes):
            return AuraLocalizationContext.localized(
                zhHans: "图片文件超过 10 MB 限制（\(bytes) 字节）",
                en: "Image file exceeds the 10 MB limit (\(bytes) bytes)"
            )
        case .unsupportedMedia:
            return AuraLocalizationContext.localized(
                zhHans: "无法识别为有效的 PNG 或 GIF 图片",
                en: "Not recognized as a valid PNG or GIF image"
            )
        case .tooManyFrames(let count):
            return AuraLocalizationContext.localized(
                zhHans: "GIF 帧数超过上限（\(count)，最多 200 帧）",
                en: "GIF frame count exceeds the limit (\(count); maximum 200 frames)"
            )
        case .imageTooLarge(let width, let height):
            return AuraLocalizationContext.localized(
                zhHans: "图片尺寸超过 1024 px 限制（\(width)×\(height)）",
                en: "Image dimensions exceed the 1024 px limit (\(width)×\(height))"
            )
        case .decodeFailed:
            return AuraLocalizationContext.localized(
                zhHans: "无法解码或缩放图片像素",
                en: "Failed to decode or scale image pixels"
            )
        case .encodedOutputTooLarge(let bytes):
            return AuraLocalizationContext.localized(
                zhHans: "转换后的光标文件超过 10 MB 限制（\(bytes) 字节）",
                en: "Converted cursor file exceeds the 10 MB limit (\(bytes) bytes)"
            )
        }
    }
}

public struct MediaConversionResult: Sendable {
    public let fileName: String
    public let data: Data
    public let isAnimated: Bool
    public let sourceNote: String
}

public enum MediaCursorConverter {
    public static let maxFileBytes = 10 * 1024 * 1024
    public static let maxEncodedBytes = 10 * 1024 * 1024
    public static let maxImageEdge = 1024
    public static let maxGifFrames = 200
    public static let staticScaleThreshold = 64
    public static let animatedMaxEdge = 48

    public static func isSupportedExtension(_ ext: String) -> Bool {
        let lower = ext.lowercased()
        return lower == "png" || lower == "gif"
    }

    public static func convert(_ data: Data, baseName: String) throws -> MediaConversionResult {
        guard !data.isEmpty else { throw MediaConvertError.empty }
        guard data.count <= maxFileBytes else { throw MediaConvertError.fileTooLarge(data.count) }

        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw MediaConvertError.unsupportedMedia
        }

        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 0 else {
            throw MediaConvertError.unsupportedMedia
        }
        guard frameCount <= maxGifFrames else {
            throw MediaConvertError.tooManyFrames(frameCount)
        }

        // 解码像素前先用 ImageIO 属性字典预检所有帧尺寸，防御解压/像素炸弹 OOM
        var maxSourceWidth = 0
        var maxSourceHeight = 0
        for index in 0..<frameCount {
            guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                  let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
                  let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
                  w > 0, h > 0 else {
                throw MediaConvertError.unsupportedMedia
            }
            guard w <= maxImageEdge, h <= maxImageEdge else {
                throw MediaConvertError.imageTooLarge(width: w, height: h)
            }
            maxSourceWidth = max(maxSourceWidth, w)
            maxSourceHeight = max(maxSourceHeight, h)
        }

        let cleanedBase = baseName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let safeBase = cleanedBase.isEmpty ? "media-cursor" : cleanedBase

        if frameCount == 1 {
            guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw MediaConvertError.decodeFailed
            }
            let curData = try encodeStaticPngAsCur(image)
            guard curData.count <= maxEncodedBytes else {
                throw MediaConvertError.encodedOutputTooLarge(curData.count)
            }
            return MediaConversionResult(
                fileName: "\(safeBase).cur",
                data: curData,
                isAnimated: false,
                sourceNote: AuraLocalizationContext.localized(
                    zhHans: "已从 PNG/GIF 转换（建议校准热点）",
                    en: "Converted from PNG/GIF (hotspot calibration recommended)"
                )
            )
        } else {
            let targetCanvas = scaledDimensions(width: maxSourceWidth, height: maxSourceHeight, maxEdge: animatedMaxEdge)
            var encodedFrames: [(image: CGImage, delay: TimeInterval, hotX: Int, hotY: Int)] = []
            encodedFrames.reserveCapacity(frameCount)

            for index in 0..<frameCount {
                try autoreleasepool {
                    guard let rawFrame = CGImageSourceCreateImageAtIndex(source, index, nil),
                          let normalized = renderCentered(rawFrame, canvasWidth: targetCanvas.width, canvasHeight: targetCanvas.height) else {
                        throw MediaConvertError.decodeFailed
                    }
                    let delay = gifFrameDelay(source: source, index: index)
                    encodedFrames.append((image: normalized, delay: delay, hotX: 0, hotY: 0))
                }
            }

            let aniData = try CapeParser.encodeAniFromFrames(frames: encodedFrames)
            guard aniData.count <= maxEncodedBytes else {
                throw MediaConvertError.encodedOutputTooLarge(aniData.count)
            }
            return MediaConversionResult(
                fileName: "\(safeBase).ani",
                data: aniData,
                isAnimated: true,
                sourceNote: AuraLocalizationContext.localized(
                    zhHans: "已从 GIF 转换（建议校准热点）",
                    en: "Converted from GIF (hotspot calibration recommended)"
                )
            )
        }
    }

    private static func encodeStaticPngAsCur(_ image: CGImage) throws -> Data {
        let maxEdge = max(image.width, image.height)
        if maxEdge <= staticScaleThreshold {
            guard let normalized = renderCentered(image, canvasWidth: image.width, canvasHeight: image.height) else {
                throw MediaConvertError.decodeFailed
            }
            return try CapeParser.encodeMultiSizeCur(entries: [
                CapeParser.CurEncodeEntry(image: normalized, hotX: 0, hotY: 0)
            ])
        } else {
            let dim1x = scaledDimensions(width: image.width, height: image.height, maxEdge: 32)
            let dim2x = (width: dim1x.width * 2, height: dim1x.height * 2)
            guard let img1x = renderCentered(image, canvasWidth: dim1x.width, canvasHeight: dim1x.height),
                  let img2x = renderCentered(image, canvasWidth: dim2x.width, canvasHeight: dim2x.height) else {
                throw MediaConvertError.decodeFailed
            }
            return try CapeParser.encodeMultiSizeCur(entries: [
                CapeParser.CurEncodeEntry(image: img1x, hotX: 0, hotY: 0),
                CapeParser.CurEncodeEntry(image: img2x, hotX: 0, hotY: 0)
            ])
        }
    }

    private static func scaledDimensions(width: Int, height: Int, maxEdge: Int) -> (width: Int, height: Int) {
        let longest = max(width, height)
        guard longest > maxEdge else { return (max(1, width), max(1, height)) }
        let ratio = Double(maxEdge) / Double(longest)
        let w = max(1, Int((Double(width) * ratio).rounded()))
        let h = max(1, Int((Double(height) * ratio).rounded()))
        return (w, h)
    }

    private static func renderCentered(_ image: CGImage, canvasWidth: Int, canvasHeight: Int) -> CGImage? {
        guard canvasWidth > 0, canvasHeight > 0 else { return nil }
        guard let ctx = CGContext(
            data: nil,
            width: canvasWidth,
            height: canvasHeight,
            bitsPerComponent: 8,
            bytesPerRow: canvasWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.clear(CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
        return ctx.makeImage()
    }

    private static func gifFrameDelay(source: CGImageSource, index: Int) -> TimeInterval {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let gifDict = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] else {
            return 0.1
        }
        if let unclamped = (gifDict[kCGImagePropertyGIFUnclampedDelayTime] as? NSNumber)?.doubleValue,
           unclamped.isFinite, unclamped > 0 {
            return max(0.02, unclamped)
        }
        if let clamped = (gifDict[kCGImagePropertyGIFDelayTime] as? NSNumber)?.doubleValue,
           clamped.isFinite, clamped > 0 {
            return max(0.02, clamped)
        }
        return 0.1
    }
}
