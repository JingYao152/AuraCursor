#!/usr/bin/env swift
// AuraCursor Native macOS AppIcon Offline Generator
// Zero third-party dependencies, zero network calls, zero TCC permissions.
// Renders deterministic sRGB PNG icon assets matching ".stitch/DESIGN.md"
// (Precision Glass Studio) and AuraPalette tokens.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Data Models

private struct IconSlot {
    let pointSize: Int
    let scale: Int

    var pixelSize: Int { pointSize * scale }

    var sizeString: String { "\(pointSize)x\(pointSize)" }
    var scaleString: String { "\(scale)x" }

    var filename: String {
        scale == 1
            ? "icon_\(pointSize)x\(pointSize).png"
            : "icon_\(pointSize)x\(pointSize)@\(scale)x.png"
    }
}

private enum OpticalTier {
    case micro      // 16pt
    case small      // 32pt
    case standard   // 128pt, 256pt, 512pt

    init(pointSize: Int) {
        if pointSize <= 16 {
            self = .micro
        } else if pointSize <= 32 {
            self = .small
        } else {
            self = .standard
        }
    }
}

private enum GeneratorError: Error, CustomStringConvertible {
    case invalidArguments(String)
    case missingSRGBColorSpace
    case contextCreationFailed(Int)
    case imageExtractionFailed(Int)
    case pngWriteFailed(String)
    case jsonEncodingFailed(String)

    var description: String {
        switch self {
        case .invalidArguments(let msg): return "Invalid arguments: \(msg)"
        case .missingSRGBColorSpace: return "Failed to create sRGB CGColorSpace."
        case .contextCreationFailed(let px): return "Failed to create \(px)x\(px) CGContext."
        case .imageExtractionFailed(let px): return "Failed to extract CGImage at \(px)x\(px)."
        case .pngWriteFailed(let path): return "Failed to write PNG to \(path)."
        case .jsonEncodingFailed(let path): return "Failed to write JSON to \(path)."
        }
    }
}

// MARK: - Design Tokens (Aligned with .stitch/DESIGN.md & AuraDesignTokens.swift)

private struct Palette {
    let colorSpace: CGColorSpace

    func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
        CGColor(colorSpace: colorSpace, components: [r, g, b, a])!
    }

    func hex(_ value: UInt32, alpha: CGFloat = 1.0) -> CGColor {
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        return rgba(r, g, b, alpha)
    }

    // Core tokens from .stitch/DESIGN.md & AuraPalette
    var opticalCobalt: CGColor { hex(0x2F7CF6) }     // Primary interactive accent
    var vectorViolet: CGColor { hex(0x8B5CF6) }      // #8B5CF6 Vector Violet
    var softViolet: CGColor { hex(0xA78BFA) }        // Luminous violet highlight
    var iceCyan: CGColor { hex(0x60A5FA) }           // Optical cobalt highlight
    var obsidianTop: CGColor { hex(0x1E2330) }       // Elevated frosted slate
    var obsidianMid: CGColor { hex(0x13161E) }       // Obsidian Slate (#121418 family)
    var obsidianBottom: CGColor { hex(0x0A0C12) }    // Deep dark glass anchor
    var pureFrost: CGColor { hex(0xF8FAFC) }         // Bright frosted highlight
}

// MARK: - Geometry Helpers

/// Builds a smooth macOS continuous squircle path using a true superellipse (n = 4.8)
/// centered inside `rect`. Symmetric across all 8 octants with zero corner discontinuities.
private func makeSquirclePath(in rect: CGRect, exponent: CGFloat = 4.8, segments: Int = 720) -> CGPath {
    let path = CGMutablePath()
    let cx = rect.midX
    let cy = rect.midY
    let rx = rect.width * 0.5
    let ry = rect.height * 0.5
    let power = 2.0 / exponent

    for i in 0..<segments {
        let theta = (CGFloat(i) / CGFloat(segments)) * 2.0 * .pi
        let cosT = cos(theta)
        let sinT = sin(theta)
        let x = cx + rx * (cosT < 0 ? -1.0 : 1.0) * pow(abs(cosT), power)
        let y = cy + ry * (sinT < 0 ? -1.0 : 1.0) * pow(abs(sinT), power)
        if i == 0 {
            path.move(to: CGPoint(x: x, y: y))
        } else {
            path.addLine(to: CGPoint(x: x, y: y))
        }
    }
    path.closeSubpath()
    return path
}

/// Builds a precision faceted cursor pointer path in Y-down 1024x1024 design space.
/// Tip (hotspot) sits at `tip`, with the body optically balanced around canvas center.
private struct CursorGeometry {
    let tip: CGPoint
    let leftBase: CGPoint
    let innerLeft: CGPoint
    let stemBottomLeft: CGPoint
    let stemBottomRight: CGPoint
    let innerRight: CGPoint
    let rightWing: CGPoint
    let ridgeTail: CGPoint

    static func make(for tier: OpticalTier) -> CursorGeometry {
        // Slight optical enlargement at 16pt/32pt so the pointer silhouette stays unmistakable.
        let scale: CGFloat
        let offsetX: CGFloat
        let offsetY: CGFloat
        switch tier {
        case .micro:
            scale = 1.08
            offsetX = 4
            offsetY = 8
        case .small:
            scale = 1.03
            offsetX = 2
            offsetY = 4
        case .standard:
            scale = 1.0
            offsetX = 0
            offsetY = 0
        }

        let center = CGPoint(x: 512, y: 512)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(
                x: center.x + (x - center.x) * scale + offsetX,
                y: center.y + (y - center.y) * scale + offsetY
            )
        }

        // Classic precision macOS-inspired sculpted pointer proportions:
        // Balanced optical breathing room for the hotspot reticle inside the 824x824 squircle.
        let tip = pt(364, 298)
        let leftBase = pt(364, 692)
        let innerLeft = pt(468, 594)
        let stemBottomLeft = pt(534, 742)
        let stemBottomRight = pt(606, 710)
        let innerRight = pt(540, 562)
        let rightWing = pt(684, 560)
        let ridgeTail = pt(570, 726)

        return CursorGeometry(
            tip: tip,
            leftBase: leftBase,
            innerLeft: innerLeft,
            stemBottomLeft: stemBottomLeft,
            stemBottomRight: stemBottomRight,
            innerRight: innerRight,
            rightWing: rightWing,
            ridgeTail: ridgeTail
        )
    }

    var fullPath: CGPath {
        let p = CGMutablePath()
        p.move(to: tip)
        p.addLine(to: leftBase)
        p.addLine(to: innerLeft)
        p.addLine(to: stemBottomLeft)
        p.addLine(to: stemBottomRight)
        p.addLine(to: innerRight)
        p.addLine(to: rightWing)
        p.closeSubpath()
        return p
    }

    /// Left/upper illuminated facet split along the central pointer spine.
    var leftFacetPath: CGPath {
        let p = CGMutablePath()
        p.move(to: tip)
        p.addLine(to: leftBase)
        p.addLine(to: innerLeft)
        p.addLine(to: stemBottomLeft)
        p.addLine(to: ridgeTail)
        p.closeSubpath()
        return p
    }

    /// Right/lower cool silver-lavender facet.
    var rightFacetPath: CGPath {
        let p = CGMutablePath()
        p.move(to: tip)
        p.addLine(to: ridgeTail)
        p.addLine(to: stemBottomRight)
        p.addLine(to: innerRight)
        p.addLine(to: rightWing)
        p.closeSubpath()
        return p
    }
}

// MARK: - Gradient Helpers

private func drawLinearGradient(
    in ctx: CGContext,
    colors: [CGColor],
    locations: [CGFloat],
    start: CGPoint,
    end: CGPoint
) {
    guard let space = colors.first?.colorSpace,
          let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)
    else { return }
    ctx.drawLinearGradient(
        gradient,
        start: start,
        end: end,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
}

private func drawRadialGradient(
    in ctx: CGContext,
    colors: [CGColor],
    locations: [CGFloat],
    center: CGPoint,
    startRadius: CGFloat = 0,
    endRadius: CGFloat
) {
    guard let space = colors.first?.colorSpace,
          let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)
    else { return }
    ctx.drawRadialGradient(
        gradient,
        startCenter: center,
        startRadius: startRadius,
        endCenter: center,
        endRadius: endRadius,
        options: [.drawsAfterEndLocation]
    )
}

// MARK: - Icon Renderer

private func renderIcon(slot: IconSlot, colorSpace: CGColorSpace) throws -> CGImage {
    let px = slot.pixelSize
    let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)

    guard let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: px * 4,
        space: colorSpace,
        bitmapInfo: bitmapInfo.rawValue
    ) else {
        throw GeneratorError.contextCreationFailed(px)
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Clear transparent canvas
    ctx.clear(CGRect(x: 0, y: 0, width: px, height: px))

    // Convert to Y-down 1024x1024 logical design coordinate system
    let scaleFactor = CGFloat(px) / 1024.0
    ctx.translateBy(x: 0, y: CGFloat(px))
    ctx.scaleBy(x: scaleFactor, y: -scaleFactor)

    let palette = Palette(colorSpace: colorSpace)
    let tier = OpticalTier(pointSize: slot.pointSize)

    // macOS HIG standard icon tile: 824x824 centered inside 1024x1024 canvas
    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = makeSquirclePath(in: tileRect)
    let cursor = CursorGeometry.make(for: tier)

    // ------------------------------------------------------------------
    // Layer 0: Grounded Ambient & Contact Drop Shadow beneath Squircle
    // Note: CGContext.setShadow uses unflipped base device coordinates
    // (negative dy shifts downward in Y-up base space).
    // ------------------------------------------------------------------
    if tier != .micro {
        ctx.saveGState()
        let blur = (tier == .small ? 22.0 : 34.0) * scaleFactor
        let dy = -(tier == .small ? 14.0 : 22.0) * scaleFactor
        ctx.setShadow(offset: CGSize(width: 0, height: dy), blur: blur, color: palette.rgba(0, 0, 0, 0.46))
        ctx.addPath(squircle)
        ctx.setFillColor(palette.obsidianBottom)
        ctx.fillPath()
        ctx.restoreGState()

        // Tight contact shadow
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -6.0 * scaleFactor),
            blur: 10.0 * scaleFactor,
            color: palette.rgba(0, 0, 0, 0.30)
        )
        ctx.addPath(squircle)
        ctx.setFillColor(palette.obsidianBottom)
        ctx.fillPath()
        ctx.restoreGState()
    } else {
        // Tight crisp shadow for 16pt icon so it stays sharp on light Dock/Finder backgrounds
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -10.0 * scaleFactor),
            blur: 18.0 * scaleFactor,
            color: palette.rgba(0, 0, 0, 0.40)
        )
        ctx.addPath(squircle)
        ctx.setFillColor(palette.obsidianBottom)
        ctx.fillPath()
        ctx.restoreGState()
    }

    // ------------------------------------------------------------------
    // Layer 1–3: Clipped Interior of Dark Glass Squircle Base
    // ------------------------------------------------------------------
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // 1A. Deep Obsidian Slate -> Graphite Frosted diagonal glass base
    drawLinearGradient(
        in: ctx,
        colors: [
            palette.obsidianTop,
            palette.obsidianMid,
            palette.obsidianBottom
        ],
        locations: [0.0, 0.52, 1.0],
        start: CGPoint(x: 160, y: 110),
        end: CGPoint(x: 880, y: 920)
    )

    // 2A. Primary Vector Violet (#8B5CF6) Aura Glow centered around cursor hotspot
    let violetAlpha: CGFloat = (tier == .micro) ? 0.62 : (tier == .small ? 0.56 : 0.52)
    drawRadialGradient(
        in: ctx,
        colors: [
            palette.hex(0x8B5CF6, alpha: violetAlpha),
            palette.hex(0x7C3AED, alpha: violetAlpha * 0.48),
            palette.hex(0x8B5CF6, alpha: 0.0)
        ],
        locations: [0.0, 0.46, 1.0],
        center: CGPoint(x: cursor.tip.x + 42, y: cursor.tip.y + 42),
        endRadius: 510
    )

    // 2B. Complementary Optical Cobalt (#2F7CF6) Studio Fill Glow (lower-right depth)
    let cobaltAlpha: CGFloat = (tier == .micro) ? 0.36 : 0.32
    drawRadialGradient(
        in: ctx,
        colors: [
            palette.hex(0x2F7CF6, alpha: cobaltAlpha),
            palette.hex(0x2563EB, alpha: cobaltAlpha * 0.35),
            palette.hex(0x2F7CF6, alpha: 0.0)
        ],
        locations: [0.0, 0.52, 1.0],
        center: CGPoint(x: 690, y: 690),
        endRadius: 470
    )

    // 2C. Subtle Frosted Glass Specular Top Sheen (Liquid Glass curved highlight)
    ctx.saveGState()
    let sheenRect = CGRect(x: 80, y: -140, width: 864, height: 470)
    ctx.addEllipse(in: sheenRect)
    ctx.clip()
    drawLinearGradient(
        in: ctx,
        colors: [
            palette.rgba(1.0, 1.0, 1.0, tier == .micro ? 0.14 : 0.12),
            palette.rgba(0.86, 0.88, 1.0, 0.04),
            palette.rgba(1.0, 1.0, 1.0, 0.0)
        ],
        locations: [0.0, 0.55, 1.0],
        start: CGPoint(x: 512, y: 100),
        end: CGPoint(x: 512, y: 340)
    )
    ctx.restoreGState()

    // 3. Precision Studio Calibration Stage & Concentric Hotspot Reticle
    drawCalibrationReticle(in: ctx, center: cursor.tip, tier: tier, palette: palette)

    // 3B. Subtle Bottom Vignette inside Squircle for depth grounding
    drawLinearGradient(
        in: ctx,
        colors: [
            palette.rgba(0.02, 0.03, 0.06, 0.0),
            palette.rgba(0.02, 0.03, 0.06, 0.34)
        ],
        locations: [0.0, 1.0],
        start: CGPoint(x: 512, y: 740),
        end: CGPoint(x: 512, y: 924)
    )

    ctx.restoreGState() // End squircle interior clip

    // ------------------------------------------------------------------
    // Layer 4: Luminous Frosted Glass Specular Rim / Bevel Border
    // ------------------------------------------------------------------
    drawGlassBevelBorder(in: ctx, tileRect: tileRect, tier: tier, palette: palette)

    // ------------------------------------------------------------------
    // Layer 5: Hero Sculpted Cursor Arrow & Hotspot Crosshair
    // ------------------------------------------------------------------
    drawSculptedCursor(in: ctx, cursor: cursor, tier: tier, scaleFactor: scaleFactor, palette: palette)
    drawHotspotCrosshairOverlay(in: ctx, tip: cursor.tip, tier: tier, palette: palette)

    guard let image = ctx.makeImage() else {
        throw GeneratorError.imageExtractionFailed(px)
    }
    return image
}

// MARK: - Sub-Layer Drawing Functions

private func drawCalibrationReticle(
    in ctx: CGContext,
    center: CGPoint,
    tier: OpticalTier,
    palette: Palette
) {
    // At 16pt micro size, omit delicate stage lines to preserve clean visual hierarchy;
    // render a crisp luminous hotspot aura ring behind the tip instead.
    switch tier {
    case .micro:
        ctx.saveGState()
        drawRadialGradient(
            in: ctx,
            colors: [
                palette.hex(0xA78BFA, alpha: 0.72),
                palette.hex(0x8B5CF6, alpha: 0.25),
                palette.hex(0x8B5CF6, alpha: 0.0)
            ],
            locations: [0.0, 0.52, 1.0],
            center: center,
            endRadius: 145
        )
        ctx.setStrokeColor(palette.hex(0xC4B5FD, alpha: 0.70))
        ctx.setLineWidth(18.0)
        ctx.strokeEllipse(in: CGRect(x: center.x - 92, y: center.y - 92, width: 184, height: 184))
        ctx.restoreGState()

    case .small:
        ctx.saveGState()
        // Soft bloom around hotspot
        drawRadialGradient(
            in: ctx,
            colors: [
                palette.hex(0xA78BFA, alpha: 0.62),
                palette.hex(0x8B5CF6, alpha: 0.22),
                palette.hex(0x8B5CF6, alpha: 0.0)
            ],
            locations: [0.0, 0.55, 1.0],
            center: center,
            endRadius: 155
        )
        // Single crisp concentric precision ring
        ctx.setStrokeColor(palette.hex(0xC4B5FD, alpha: 0.60))
        ctx.setLineWidth(11.0)
        ctx.strokeEllipse(in: CGRect(x: center.x - 92, y: center.y - 92, width: 184, height: 184))
        ctx.restoreGState()

    case .standard:
        ctx.saveGState()

        // Subtle studio workbench grid lines centered on the hotspot (clipped & gently faded)
        let gridSpacing: CGFloat = 82.0
        ctx.setLineWidth(1.5)
        ctx.setStrokeColor(palette.rgba(0.92, 0.94, 1.0, 0.045))
        for step in -8...8 {
            if step == 0 { continue }
            let x = center.x + CGFloat(step) * gridSpacing
            let y = center.y + CGFloat(step) * gridSpacing
            ctx.move(to: CGPoint(x: x, y: 100))
            ctx.addLine(to: CGPoint(x: x, y: 924))
            ctx.move(to: CGPoint(x: 100, y: y))
            ctx.addLine(to: CGPoint(x: 924, y: y))
        }
        ctx.strokePath()

        // Primary orthogonal calibration axes through hotspot (subtle instrument hairlines)
        ctx.setLineWidth(2.2)
        ctx.setStrokeColor(palette.hex(0xA78BFA, alpha: 0.16))
        ctx.move(to: CGPoint(x: center.x, y: 112))
        ctx.addLine(to: CGPoint(x: center.x, y: 912))
        ctx.move(to: CGPoint(x: 112, y: center.y))
        ctx.addLine(to: CGPoint(x: 912, y: center.y))
        ctx.strokePath()

        // Luminous Vector Violet core halo right behind the hotspot
        drawRadialGradient(
            in: ctx,
            colors: [
                palette.hex(0xC4B5FD, alpha: 0.62),
                palette.hex(0x8B5CF6, alpha: 0.32),
                palette.hex(0x2F7CF6, alpha: 0.08),
                palette.hex(0x8B5CF6, alpha: 0.0)
            ],
            locations: [0.0, 0.34, 0.72, 1.0],
            center: center,
            endRadius: 190
        )

        // Outer dashed calibration ring
        ctx.saveGState()
        ctx.setStrokeColor(palette.hex(0x93C5FD, alpha: 0.24))
        ctx.setLineWidth(2.6)
        ctx.setLineDash(phase: 0, lengths: [10, 10])
        ctx.strokeEllipse(in: CGRect(x: center.x - 142, y: center.y - 142, width: 284, height: 284))
        ctx.restoreGState()

        // Inner crisp luminous calibration ring
        ctx.setStrokeColor(palette.hex(0xC4B5FD, alpha: 0.56))
        ctx.setLineWidth(4.5)
        ctx.strokeEllipse(in: CGRect(x: center.x - 84, y: center.y - 84, width: 168, height: 168))

        // Precision micro calibration ticks on the axes
        ctx.setStrokeColor(palette.hex(0xDDD6FE, alpha: 0.34))
        ctx.setLineWidth(2.2)
        let tickOffsets: [CGFloat] = [-142, 142]
        for d in tickOffsets {
            // Horizontal axis vertical ticks
            ctx.move(to: CGPoint(x: center.x + d, y: center.y - 8))
            ctx.addLine(to: CGPoint(x: center.x + d, y: center.y + 8))
            // Vertical axis horizontal ticks
            ctx.move(to: CGPoint(x: center.x - 8, y: center.y + d))
            ctx.addLine(to: CGPoint(x: center.x + 8, y: center.y + d))
        }
        ctx.strokePath()

        ctx.restoreGState()
    }
}

private func drawGlassBevelBorder(
    in ctx: CGContext,
    tileRect: CGRect,
    tier: OpticalTier,
    palette: Palette
) {
    // 1. Subtle crisp outer hairline so dark glass tile separates cleanly on Light Mode backgrounds
    let outerSquircle = makeSquirclePath(in: tileRect)
    ctx.saveGState()
    ctx.addPath(outerSquircle)
    ctx.setStrokeColor(palette.rgba(0.02, 0.03, 0.06, tier == .micro ? 0.65 : 0.45))
    ctx.setLineWidth(tier == .micro ? 16.0 : (tier == .small ? 8.0 : 3.0))
    ctx.strokePath()
    ctx.restoreGState()

    // 2. Soft Luminous Gradient Specular Inner Rim (Frosted White -> Vector Violet -> Optical Cobalt)
    let inset: CGFloat = (tier == .micro) ? 14.0 : (tier == .small ? 9.0 : 5.0)
    let rimWidth: CGFloat = (tier == .micro) ? 24.0 : (tier == .small ? 14.0 : 7.5)
    let innerSquircle = makeSquirclePath(in: tileRect.insetBy(dx: inset, dy: inset))

    ctx.saveGState()
    ctx.addPath(innerSquircle)
    ctx.setLineWidth(rimWidth)
    ctx.replacePathWithStrokedPath()
    ctx.clip()

    let rimBoost: CGFloat = (tier == .micro) ? 1.25 : 1.0
    drawLinearGradient(
        in: ctx,
        colors: [
            palette.rgba(1.0, 1.0, 1.0, min(1.0, 0.56 * rimBoost)),
            palette.hex(0xC4B5FD, alpha: min(1.0, 0.40 * rimBoost)),
            palette.hex(0x60A5FA, alpha: min(1.0, 0.28 * rimBoost)),
            palette.rgba(1.0, 1.0, 1.0, min(1.0, 0.14 * rimBoost))
        ],
        locations: [0.0, 0.34, 0.70, 1.0],
        start: CGPoint(x: tileRect.minX + 60, y: tileRect.minY + 40),
        end: CGPoint(x: tileRect.maxX - 40, y: tileRect.maxY - 40)
    )
    ctx.restoreGState()
}

private func drawSculptedCursor(
    in ctx: CGContext,
    cursor: CursorGeometry,
    tier: OpticalTier,
    scaleFactor: CGFloat,
    palette: Palette
) {
    let fullPath = cursor.fullPath

    // 5A. Ambient Vector Violet Bloom directly under cursor body
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -4.0 * scaleFactor),
        blur: (tier == .micro ? 28.0 : 44.0) * scaleFactor,
        color: palette.hex(0x8B5CF6, alpha: tier == .micro ? 0.65 : 0.48)
    )
    ctx.addPath(fullPath)
    ctx.setFillColor(palette.pureFrost)
    ctx.fillPath()
    ctx.restoreGState()

    // 5B. Grounded Dark Elevation Shadow so the cursor floats crisply above the glass stage
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 8.0 * scaleFactor, height: -22.0 * scaleFactor),
        blur: (tier == .micro ? 20.0 : 30.0) * scaleFactor,
        color: palette.rgba(0.02, 0.02, 0.05, 0.62)
    )
    ctx.addPath(fullPath)
    ctx.setFillColor(palette.pureFrost)
    ctx.fillPath()
    ctx.restoreGState()

    // 5C. Sculpted Dual-Facet Fill
    // Left/upper facet: bright crisp luminous frost white
    ctx.saveGState()
    ctx.addPath(cursor.leftFacetPath)
    ctx.clip()
    drawLinearGradient(
        in: ctx,
        colors: [
            palette.hex(0xFFFFFF),
            palette.hex(0xF1F5FF),
            palette.hex(0xDCE5FA)
        ],
        locations: [0.0, 0.55, 1.0],
        start: cursor.tip,
        end: cursor.stemBottomLeft
    )
    ctx.restoreGState()

    // Right/lower facet: subtle cool anodized silver-lavender (keeps high contrast while adding 3D form)
    ctx.saveGState()
    ctx.addPath(cursor.rightFacetPath)
    ctx.clip()
    drawLinearGradient(
        in: ctx,
        colors: [
            palette.hex(0xEAF0FF),
            palette.hex(0xCBD7F4),
            palette.hex(0xB4C2E8)
        ],
        locations: [0.0, 0.55, 1.0],
        start: cursor.tip,
        end: cursor.stemBottomRight
    )
    ctx.restoreGState()

    // Subtle specular central spine highlight at standard sizes
    if tier == .standard {
        ctx.saveGState()
        ctx.addPath(fullPath)
        ctx.clip()
        ctx.setStrokeColor(palette.rgba(1.0, 1.0, 1.0, 0.55))
        ctx.setLineWidth(3.0)
        ctx.move(to: cursor.tip)
        ctx.addLine(to: cursor.ridgeTail)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // 5D. Crisp Luminous Rim Outline around the Cursor Arrow
    ctx.saveGState()
    ctx.addPath(fullPath)
    ctx.setLineJoin(.round)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(palette.rgba(1.0, 1.0, 1.0, tier == .micro ? 0.96 : 0.88))
    ctx.setLineWidth(tier == .micro ? 14.0 : (tier == .small ? 9.0 : 5.0))
    ctx.strokePath()
    ctx.restoreGState()
}

private func drawHotspotCrosshairOverlay(
    in ctx: CGContext,
    tip: CGPoint,
    tier: OpticalTier,
    palette: Palette
) {
    ctx.saveGState()
    ctx.setLineCap(.round)

    // Cardinal precision crosshair ticks radiating cleanly from the hotspot tip
    // leaving a crisp gap around the exact pointer apex so the tip stays sharp.
    let innerGap: CGFloat
    let outerLen: CGFloat
    let tickWidth: CGFloat
    let coreRadius: CGFloat
    let haloRadius: CGFloat

    switch tier {
    case .micro:
        innerGap = 46.0
        outerLen = 114.0
        tickWidth = 20.0
        coreRadius = 22.0
        haloRadius = 42.0
    case .small:
        innerGap = 42.0
        outerLen = 112.0
        tickWidth = 12.0
        coreRadius = 16.0
        haloRadius = 34.0
    case .standard:
        innerGap = 36.0
        outerLen = 108.0
        tickWidth = 7.0
        coreRadius = 11.5
        haloRadius = 26.0
    }

    // 4 cardinal ticks (top, left, bottom, right) — luminous violet-white stroke
    // Subtle violet-indigo backing gives contrast without dark blotches over the arrow tip.
    let directions: [(CGFloat, CGFloat)] = [(0, -1), (-1, 0), (0, 1), (1, 0)]
    for (dx, dy) in directions {
        let p1 = CGPoint(x: tip.x + dx * innerGap, y: tip.y + dy * innerGap)
        let p2 = CGPoint(x: tip.x + dx * outerLen, y: tip.y + dy * outerLen)
        ctx.move(to: p1)
        ctx.addLine(to: p2)
    }
    ctx.setStrokeColor(palette.hex(0x4C1D95, alpha: 0.48))
    ctx.setLineWidth(tickWidth + (tier == .standard ? 4.0 : 6.0))
    ctx.strokePath()

    for (dx, dy) in directions {
        let p1 = CGPoint(x: tip.x + dx * innerGap, y: tip.y + dy * innerGap)
        let p2 = CGPoint(x: tip.x + dx * outerLen, y: tip.y + dy * outerLen)
        ctx.move(to: p1)
        ctx.addLine(to: p2)
    }
    ctx.setStrokeColor(palette.hex(0xDDD6FE, alpha: 0.96))
    ctx.setLineWidth(tickWidth)
    ctx.strokePath()

    // Radiant Vector Violet hotspot precision beacon directly on the cursor tip
    drawRadialGradient(
        in: ctx,
        colors: [
            palette.hex(0x8B5CF6, alpha: 0.92),
            palette.hex(0x8B5CF6, alpha: 0.35),
            palette.hex(0x8B5CF6, alpha: 0.0)
        ],
        locations: [0.0, 0.55, 1.0],
        center: tip,
        endRadius: haloRadius * 1.45
    )

    // Crisp violet precision ring + pure white pinpoint core at the exact hotspot
    ctx.setFillColor(palette.hex(0x8B5CF6, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: tip.x - haloRadius * 0.62, y: tip.y - haloRadius * 0.62, width: haloRadius * 1.24, height: haloRadius * 1.24))

    ctx.setFillColor(palette.hex(0xFFFFFF, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: tip.x - coreRadius, y: tip.y - coreRadius, width: coreRadius * 2.0, height: coreRadius * 2.0))

    ctx.restoreGState()
}

// MARK: - Deterministic File Writers

private func writePNG(image: CGImage, to url: URL) throws {
    let buffer = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(
        buffer as CFMutableData,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        throw GeneratorError.pngWriteFailed(url.path)
    }

    // Explicit deterministic properties (no variable metadata/timestamps)
    let properties: [CFString: Any] = [
        kCGImagePropertyPNGDictionary: [
            kCGImagePropertyPNGInterlaceType: 0
        ]
    ]
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
        throw GeneratorError.pngWriteFailed(url.path)
    }
    try (buffer as Data).write(to: url, options: .atomic)
}

private func writeDeterministicJSON(_ object: Any, to url: URL) throws {
    guard JSONSerialization.isValidJSONObject(object) else {
        throw GeneratorError.jsonEncodingFailed(url.path)
    }
    var data = try JSONSerialization.data(
        withJSONObject: object,
        options: [.prettyPrinted, .sortedKeys]
    )
    if data.last != 0x0A {
        data.append(0x0A)
    }
    try data.write(to: url, options: .atomic)
}

// MARK: - CLI Entry Point

private func validateOutputValue(_ raw: String) throws -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, !trimmed.hasPrefix("-") else {
        throw GeneratorError.invalidArguments("--output requires a non-empty directory path.")
    }
    return raw
}

private func parseOutputDirectory(arguments: [String], scriptPath: String) throws -> URL {
    var outputOverride: String?
    var idx = 1
    while idx < arguments.count {
        let arg = arguments[idx]
        if arg == "-h" || arg == "--help" {
            print("""
            Usage: swift scripts/generate-app-icon.swift [--output <Assets.xcassets path>]

            Generates deterministic offline macOS AppIcon assets (16x16..512x512 @1x/@2x,
            up to 1024x1024) and Asset Catalog Contents.json manifests.
            """)
            exit(0)
        } else if arg == "--output" {
            guard outputOverride == nil else {
                throw GeneratorError.invalidArguments("Duplicate --output argument.")
            }
            guard idx + 1 < arguments.count else {
                throw GeneratorError.invalidArguments("--output requires a non-empty directory path.")
            }
            outputOverride = try validateOutputValue(arguments[idx + 1])
            idx += 2
        } else if arg.hasPrefix("--output=") {
            guard outputOverride == nil else {
                throw GeneratorError.invalidArguments("Duplicate --output argument.")
            }
            let value = String(arg.dropFirst("--output=".count))
            outputOverride = try validateOutputValue(value)
            idx += 1
        } else {
            throw GeneratorError.invalidArguments("Unknown argument: \(arg)")
        }
    }

    if let custom = outputOverride {
        return URL(fileURLWithPath: custom, isDirectory: true).standardizedFileURL
    }

    // Default: <repo-root>/app/Assets.xcassets resolved from scripts/generate-app-icon.swift
    let scriptURL = URL(fileURLWithPath: scriptPath)
        .resolvingSymlinksInPath()
        .standardizedFileURL
    let repoRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
    return repoRoot
        .appendingPathComponent("app", isDirectory: true)
        .appendingPathComponent("Assets.xcassets", isDirectory: true)
}

private func ensureDirectoryOrThrow(_ url: URL, fm: FileManager) throws {
    var isDir: ObjCBool = false
    if fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue {
        throw GeneratorError.invalidArguments("Output path exists and is not a directory: \(url.path)")
    }
    try fm.createDirectory(at: url, withIntermediateDirectories: true)
}

private func main() throws {
    let assetsRoot = try parseOutputDirectory(
        arguments: CommandLine.arguments,
        scriptPath: #filePath
    )
    let appIconSetDir = assetsRoot.appendingPathComponent("AppIcon.appiconset", isDirectory: true)

    let fm = FileManager.default
    try ensureDirectoryOrThrow(assetsRoot, fm: fm)
    try ensureDirectoryOrThrow(appIconSetDir, fm: fm)

    guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else {
        throw GeneratorError.missingSRGBColorSpace
    }

    let slots: [IconSlot] = [
        IconSlot(pointSize: 16, scale: 1),
        IconSlot(pointSize: 16, scale: 2),
        IconSlot(pointSize: 32, scale: 1),
        IconSlot(pointSize: 32, scale: 2),
        IconSlot(pointSize: 128, scale: 1),
        IconSlot(pointSize: 128, scale: 2),
        IconSlot(pointSize: 256, scale: 1),
        IconSlot(pointSize: 256, scale: 2),
        IconSlot(pointSize: 512, scale: 1),
        IconSlot(pointSize: 512, scale: 2)
    ]

    var imageEntries: [[String: String]] = []
    for slot in slots {
        let image = try renderIcon(slot: slot, colorSpace: sRGB)
        guard image.width == slot.pixelSize, image.height == slot.pixelSize else {
            throw GeneratorError.imageExtractionFailed(slot.pixelSize)
        }
        let pngURL = appIconSetDir.appendingPathComponent(slot.filename)
        try writePNG(image: image, to: pngURL)

        imageEntries.append([
            "filename": slot.filename,
            "idiom": "mac",
            "scale": slot.scaleString,
            "size": slot.sizeString
        ])
    }

    // Root Assets.xcassets/Contents.json
    let rootContents: [String: Any] = [
        "info": [
            "author": "xcode",
            "version": 1
        ]
    ]
    try writeDeterministicJSON(
        rootContents,
        to: assetsRoot.appendingPathComponent("Contents.json")
    )

    // AppIcon.appiconset/Contents.json
    let appIconContents: [String: Any] = [
        "images": imageEntries,
        "info": [
            "author": "xcode",
            "version": 1
        ]
    ]
    try writeDeterministicJSON(
        appIconContents,
        to: appIconSetDir.appendingPathComponent("Contents.json")
    )

    // Remove any stale files left in AppIcon.appiconset from earlier schema iterations
    let expectedFilenames = Set(slots.map(\.filename)).union(["Contents.json"])
    let existingItems = try fm.contentsOfDirectory(at: appIconSetDir, includingPropertiesForKeys: nil)
    for itemURL in existingItems where !expectedFilenames.contains(itemURL.lastPathComponent) {
        try fm.removeItem(at: itemURL)
    }

    print("Generated \(slots.count) macOS AppIcon assets in \(appIconSetDir.path)")
}

do {
    try main()
} catch {
    fputs("Error: \(error)\n", stderr)
    exit(1)
}
