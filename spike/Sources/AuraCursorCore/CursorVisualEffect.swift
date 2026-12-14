import CoreGraphics
import Foundation

public struct CursorTintPreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let hex: String

    public init(name: String, hex: String) {
        self.id = hex
        self.name = name
        self.hex = hex
    }
}

public struct CursorVisualStylePreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let effect: CursorVisualEffect

    public init(id: String, name: String, subtitle: String, effect: CursorVisualEffect) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.effect = effect
    }
}

public struct CursorVisualEffect: Codable, Equatable, Hashable, Sendable {
    public var tintHex: String?
    public var tintIntensity: Double
    public var shadowOpacity: Double

    public static let none = CursorVisualEffect(tintHex: nil, tintIntensity: 0.78, shadowOpacity: 0.0)
    public static let defaultShadowOpacity: Double = 0.42

    public static var tintPresets: [CursorTintPreset] {
        [
            CursorTintPreset(
                name: AuraLocalizationContext.localized(zhHans: "钴蓝", en: "Cobalt Blue"),
                hex: "#2F7CF6"
            ),
            CursorTintPreset(
                name: AuraLocalizationContext.localized(zhHans: "矢量紫", en: "Vector Violet"),
                hex: "#8B5CF6"
            ),
            CursorTintPreset(
                name: AuraLocalizationContext.localized(zhHans: "翠绿", en: "Emerald Green"),
                hex: "#22C55E"
            ),
            CursorTintPreset(
                name: AuraLocalizationContext.localized(zhHans: "琥珀", en: "Amber"),
                hex: "#F59E0B"
            ),
            CursorTintPreset(
                name: AuraLocalizationContext.localized(zhHans: "绯红", en: "Crimson"),
                hex: "#EF4444"
            ),
            CursorTintPreset(
                name: AuraLocalizationContext.localized(zhHans: "纯白", en: "Pure White"),
                hex: "#FFFFFF"
            ),
            CursorTintPreset(
                name: AuraLocalizationContext.localized(zhHans: "曜石", en: "Obsidian"),
                hex: "#14181F"
            )
        ]
    }

    public static var stylePresets: [CursorVisualStylePreset] {
        [
            CursorVisualStylePreset(
                id: "original",
                name: AuraLocalizationContext.localized(zhHans: "还原原色", en: "Original Colors"),
                subtitle: AuraLocalizationContext.localized(
                    zhHans: "移除着色与柔和阴影",
                    en: "Remove tinting and soft drop shadow"
                ),
                effect: .none
            ),
            CursorVisualStylePreset(
                id: "cyber-cyan",
                name: AuraLocalizationContext.localized(zhHans: "赛博青光", en: "Cyber Cyan"),
                subtitle: AuraLocalizationContext.localized(
                    zhHans: "高通透青色光感 + 轻度投影",
                    en: "Translucent cyan glow with light drop shadow"
                ),
                effect: CursorVisualEffect(tintHex: "#06B6D4", tintIntensity: 0.82, shadowOpacity: 0.36)
            ),
            CursorVisualStylePreset(
                id: "warm-amber",
                name: AuraLocalizationContext.localized(zhHans: "暖琥珀", en: "Warm Amber"),
                subtitle: AuraLocalizationContext.localized(
                    zhHans: "温暖琥珀金 + 柔和轮廓投影",
                    en: "Warm amber gold with soft contour shadow"
                ),
                effect: CursorVisualEffect(tintHex: "#F59E0B", tintIntensity: 0.78, shadowOpacity: 0.38)
            ),
            CursorVisualStylePreset(
                id: "high-contrast-yellow",
                name: AuraLocalizationContext.localized(zhHans: "护眼高对比黄", en: "High-Contrast Yellow"),
                subtitle: AuraLocalizationContext.localized(
                    zhHans: "深色背景高可见度 + 强阴影",
                    en: "High visibility on dark backgrounds with strong shadow"
                ),
                effect: CursorVisualEffect(tintHex: "#FACC15", tintIntensity: 0.90, shadowOpacity: 0.48)
            ),
            CursorVisualStylePreset(
                id: "vector-violet",
                name: AuraLocalizationContext.localized(zhHans: "矢量柔光紫", en: "Vector Soft Violet"),
                subtitle: AuraLocalizationContext.localized(
                    zhHans: "柔和紫罗兰 + 均衡立体投影",
                    en: "Soft violet tint with balanced dimensional shadow"
                ),
                effect: CursorVisualEffect(tintHex: "#8B5CF6", tintIntensity: 0.78, shadowOpacity: 0.42)
            ),
            CursorVisualStylePreset(
                id: "obsidian-shadow",
                name: AuraLocalizationContext.localized(zhHans: "曜石投影", en: "Obsidian Shadow"),
                subtitle: AuraLocalizationContext.localized(
                    zhHans: "保留原色纹理，仅增强深色投影",
                    en: "Keep original colors with a deeper dark shadow"
                ),
                effect: CursorVisualEffect(tintHex: nil, tintIntensity: 0.78, shadowOpacity: 0.50)
            )
        ]
    }

    public init(
        tintHex: String? = nil,
        tintIntensity: Double = 0.78,
        shadowOpacity: Double = 0.0
    ) {
        self.tintHex = Self.normalizedHex(tintHex)
        self.tintIntensity = Self.clamp(tintIntensity, min: 0.0, max: 1.0, fallback: 0.78)
        self.shadowOpacity = Self.clamp(shadowOpacity, min: 0.0, max: 0.65, fallback: 0.0)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawHex = try container.decodeIfPresent(String.self, forKey: .tintHex)
        let rawIntensity = try container.decodeIfPresent(Double.self, forKey: .tintIntensity) ?? 0.78
        let rawShadow = try container.decodeIfPresent(Double.self, forKey: .shadowOpacity) ?? 0.0
        self.init(tintHex: rawHex, tintIntensity: rawIntensity, shadowOpacity: rawShadow)
    }

    public var isIdentity: Bool {
        (tintHex == nil || tintIntensity <= 0.001) && shadowOpacity <= 0.001
    }

    public var hasShadow: Bool {
        shadowOpacity > 0.001
    }

    public static func normalizedHex(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard parseRGB(trimmed) != nil else { return nil }
        return trimmed.hasPrefix("#") ? trimmed : "#\(trimmed)"
    }

    public static func parseRGB(_ hex: String) -> (r: CGFloat, g: CGFloat, b: CGFloat)? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = cleaned.hasPrefix("#") ? String(cleaned.dropFirst()) : cleaned
        guard stripped.count == 6, let value = UInt32(stripped, radix: 16) else {
            return nil
        }
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        return (r, g, b)
    }

    /// 对单张 CGImage 或垂直拼接的多帧 sprite sheet 非破坏性应用着色与柔和阴影，保持尺寸与热点不变。
    public static func apply(
        _ effect: CursorVisualEffect,
        to image: CGImage,
        frameCount: Int = 1
    ) -> CGImage? {
        guard !effect.isIdentity else { return image }
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }

        let safeFrames = max(1, frameCount)
        if safeFrames > 1 && height % safeFrames == 0 {
            let frameHeight = height / safeFrames
            guard let outputCtx = makeContext(width: width, height: height) else { return nil }
            for index in 0..<safeFrames {
                let cropRect = CGRect(x: 0, y: index * frameHeight, width: width, height: frameHeight)
                guard let frameCG = image.cropping(to: cropRect),
                      let styledFrame = applySingleFrame(effect, to: frameCG) else {
                    continue
                }
                // CGImage cropping uses top-left origin; CGContext draw uses bottom-left origin
                let destY = height - (index + 1) * frameHeight
                let destRect = CGRect(x: 0, y: destY, width: width, height: frameHeight)
                outputCtx.saveGState()
                outputCtx.clip(to: destRect)
                outputCtx.draw(styledFrame, in: destRect)
                outputCtx.restoreGState()
            }
            return outputCtx.makeImage()
        }

        return applySingleFrame(effect, to: image)
    }

    private static func applySingleFrame(_ effect: CursorVisualEffect, to image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height
        let rect = CGRect(x: 0, y: 0, width: width, height: height)

        // Step 1: 如果启用了着色，先在独立上下文中按 .sourceAtop 混合，保留 Alpha 轮廓
        var workingImage = image
        if let hex = effect.tintHex,
           effect.tintIntensity > 0.001,
           let rgb = parseRGB(hex),
           let tintCtx = makeContext(width: width, height: height) {
            tintCtx.draw(image, in: rect)
            tintCtx.setBlendMode(.sourceAtop)
            tintCtx.setFillColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: CGFloat(effect.tintIntensity))
            tintCtx.fill(rect)
            if let tinted = tintCtx.makeImage() {
                workingImage = tinted
            }
        }

        // Step 2: 如果启用了柔和阴影，在原尺寸画布内绘制阴影与着色后的光标
        guard effect.shadowOpacity > 0.001 else {
            return workingImage
        }
        guard let shadowCtx = makeContext(width: width, height: height) else {
            return workingImage
        }
        let scaleFactor = max(1.0, CGFloat(max(width, height)) / 32.0)
        let blur = min(9.0, max(1.5, 1.8 * scaleFactor))
        let offsetY = -max(1.0, min(3.0, scaleFactor.rounded()))
        shadowCtx.setShadow(
            offset: CGSize(width: 0, height: offsetY),
            blur: blur,
            color: CGColor(gray: 0, alpha: CGFloat(effect.shadowOpacity))
        )
        shadowCtx.draw(workingImage, in: rect)
        return shadowCtx.makeImage()
    }

    private static func makeContext(width: Int, height: Int) -> CGContext? {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx
    }

    private static func clamp(_ value: Double, min lower: Double, max upper: Double, fallback: Double) -> Double {
        guard value.isFinite else { return fallback }
        return Swift.min(Swift.max(value, lower), upper)
    }
}
