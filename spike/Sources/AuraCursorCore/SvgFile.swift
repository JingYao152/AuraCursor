import CoreGraphics
import Foundation

public enum SvgError: Error, LocalizedError, Equatable {
    case fileTooLarge(limitBytes: Int)
    case unsafeContent(String)
    case tooManyElements(limit: Int)
    case nestingTooDeep(limit: Int)
    case malformedXML(String)
    case emptyGraphics
    case renderFailed(String)

    public var errorDescription: String? {
        switch self {
        case .fileTooLarge(let limitBytes):
            let limitMB = max(1, limitBytes / (1024 * 1024))
            return AuraLocalizationContext.localized(
                zhHans: "SVG 文件超过安全上限（\(limitMB) MB）",
                en: "SVG file exceeds the safety limit (\(limitMB) MB)"
            )
        case .unsafeContent(let detail):
            return AuraLocalizationContext.localized(
                zhHans: "SVG 包含不安全内容（\(detail)），已拒绝导入",
                en: "SVG contains unsafe content (\(detail)) and was rejected"
            )
        case .tooManyElements(let limit):
            return AuraLocalizationContext.localized(
                zhHans: "SVG 元素数量超过上限（最多 \(limit) 个）",
                en: "SVG element count exceeds the limit (maximum \(limit))"
            )
        case .nestingTooDeep(let limit):
            return AuraLocalizationContext.localized(
                zhHans: "SVG 分组嵌套层级过深（最多 \(limit) 层）",
                en: "SVG group nesting is too deep (maximum \(limit) levels)"
            )
        case .malformedXML(let detail):
            return AuraLocalizationContext.localized(
                zhHans: "SVG XML 解析失败：\(detail)",
                en: "Failed to parse SVG XML: \(detail)"
            )
        case .emptyGraphics:
            return AuraLocalizationContext.localized(
                zhHans: "该 SVG 未包含可渲染的矢量路径或图形",
                en: "This SVG contains no renderable vector paths or shapes"
            )
        case .renderFailed(let detail):
            return AuraLocalizationContext.localized(
                zhHans: "SVG 矢量光栅化失败：\(detail)",
                en: "Failed to rasterize SVG vector graphics: \(detail)"
            )
        }
    }
}

public struct SvgColor: Equatable, Sendable {
    public let r: CGFloat
    public let g: CGFloat
    public let b: CGFloat
    public let a: CGFloat

    public init(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public static let black = SvgColor(r: 0, g: 0, b: 0, a: 1)
    public static let white = SvgColor(r: 1, g: 1, b: 1, a: 1)
    public static let clear = SvgColor(r: 0, g: 0, b: 0, a: 0)
}

public struct SvgGradientStop: Equatable, Sendable {
    public let offset: CGFloat
    public let color: SvgColor
}

public enum SvgGradient: Equatable, Sendable {
    case linear(x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat, objectBoundingBox: Bool, stops: [SvgGradientStop])
    case radial(cx: CGFloat, cy: CGFloat, r: CGFloat, objectBoundingBox: Bool, stops: [SvgGradientStop])
}

public enum SvgPaint: Equatable, Sendable {
    case none
    case color(SvgColor)
    case url(String)
}

public struct SvgStyle: Equatable, Sendable {
    public var fill: SvgPaint?
    public var stroke: SvgPaint?
    public var strokeWidth: CGFloat?
    public var strokeLineCap: CGLineCap?
    public var strokeLineJoin: CGLineJoin?
    public var strokeMiterLimit: CGFloat?
    public var opacity: CGFloat?
    public var fillOpacity: CGFloat?
    public var strokeOpacity: CGFloat?
    public var fillRuleEvenOdd: Bool?

    public static let rootDefault = SvgStyle(
        fill: .color(.black),
        stroke: SvgPaint.none,
        strokeWidth: 1,
        strokeLineCap: .butt,
        strokeLineJoin: .miter,
        strokeMiterLimit: 4,
        opacity: 1,
        fillOpacity: 1,
        strokeOpacity: 1,
        fillRuleEvenOdd: false
    )

    public func merged(over parent: SvgStyle) -> SvgStyle {
        SvgStyle(
            fill: fill ?? parent.fill,
            stroke: stroke ?? parent.stroke,
            strokeWidth: strokeWidth ?? parent.strokeWidth,
            strokeLineCap: strokeLineCap ?? parent.strokeLineCap,
            strokeLineJoin: strokeLineJoin ?? parent.strokeLineJoin,
            strokeMiterLimit: strokeMiterLimit ?? parent.strokeMiterLimit,
            opacity: opacity ?? 1,
            fillOpacity: fillOpacity ?? parent.fillOpacity,
            strokeOpacity: strokeOpacity ?? parent.strokeOpacity,
            fillRuleEvenOdd: fillRuleEvenOdd ?? parent.fillRuleEvenOdd
        )
    }
}

public enum SvgNode: Sendable {
    case group(transform: CGAffineTransform, style: SvgStyle, children: [SvgNode])
    case path(d: String, transform: CGAffineTransform, style: SvgStyle)
    case rect(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, rx: CGFloat, ry: CGFloat, transform: CGAffineTransform, style: SvgStyle)
    case circle(cx: CGFloat, cy: CGFloat, r: CGFloat, transform: CGAffineTransform, style: SvgStyle)
    case ellipse(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat, transform: CGAffineTransform, style: SvgStyle)
    case line(x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat, transform: CGAffineTransform, style: SvgStyle)
    case polyline(points: [CGPoint], closed: Bool, transform: CGAffineTransform, style: SvgStyle)

    var hasDrawableShape: Bool {
        switch self {
        case .group(_, _, let children):
            return children.contains { $0.hasDrawableShape }
        default:
            return true
        }
    }
}

public struct SvgMultiScaleImages {
    public let logicalSize: CGSize
    public let image1x: CGImage
    public let image2x: CGImage
    public let image3x: CGImage

    public var additionalSheets: [CGImage] {
        [image2x, image3x]
    }
}

public struct SvgFile {
    public static let minLogicalSize = 16
    public static let maxLogicalSize = 64
    public static let presetLogicalSizes = [24, 32, 48]

    public let viewBox: CGRect
    public let defaultLogicalSize: Int
    /// 可选热点（在 viewBox 坐标系下）；为 nil 时默认左上角 (0, 0)
    public let declaredHotspotInViewBox: CGPoint?
    public let gradients: [String: SvgGradient]
    public let nodes: [SvgNode]

    public func logicalDimensions(for maxSide: Int? = nil) -> CGSize {
        let clampedSide = CGFloat(Self.clampedLogicalSize(maxSide ?? defaultLogicalSize))
        let vbW = max(1, viewBox.width)
        let vbH = max(1, viewBox.height)
        if vbW >= vbH {
            let h = max(1, (clampedSide * vbH / vbW).rounded())
            return CGSize(width: clampedSide, height: h)
        } else {
            let w = max(1, (clampedSide * vbW / vbH).rounded())
            return CGSize(width: w, height: clampedSide)
        }
    }

    public func defaultHotspot(for maxSide: Int? = nil) -> CGPoint {
        guard let raw = declaredHotspotInViewBox else {
            return .zero
        }
        let dims = logicalDimensions(for: maxSide)
        let nx = (raw.x - viewBox.minX) / max(1, viewBox.width)
        let ny = (raw.y - viewBox.minY) / max(1, viewBox.height)
        let hx = min(max(0, (nx * dims.width).rounded()), max(0, dims.width - 1))
        let hy = min(max(0, (ny * dims.height).rounded()), max(0, dims.height - 1))
        return CGPoint(x: hx, y: hy)
    }

    public static func clampedLogicalSize(_ value: Int) -> Int {
        min(max(value, minLogicalSize), maxLogicalSize)
    }

    public func render(logicalSize: Int? = nil, scale: Int = 1) throws -> CGImage {
        try SvgRenderer.render(self, logicalSize: logicalSize, scale: scale)
    }

    public func renderMultiScale(logicalSize: Int? = nil) throws -> SvgMultiScaleImages {
        let dims = logicalDimensions(for: logicalSize)
        let img1 = try SvgRenderer.render(self, logicalSize: logicalSize, scale: 1)
        let img2 = try SvgRenderer.render(self, logicalSize: logicalSize, scale: 2)
        let img3 = try SvgRenderer.render(self, logicalSize: logicalSize, scale: 3)
        return SvgMultiScaleImages(logicalSize: dims, image1x: img1, image2x: img2, image3x: img3)
    }
}

public enum SvgParser {
    public static let maxFileSize = 2 * 1024 * 1024 // 2 MB
    public static let maxElementCount = 2000
    public static let maxNestingDepth = 64

    public static func looksLikeSVG(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }
        let prefixCount = min(data.count, 4096)
        let prefix = String(decoding: data.prefix(prefixCount), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return prefix.contains("<svg")
    }

    public static func parse(_ data: Data) throws -> SvgFile {
        guard data.count <= maxFileSize else {
            throw SvgError.fileTooLarge(limitBytes: maxFileSize)
        }
        guard !data.isEmpty else {
            throw SvgError.malformedXML(
                AuraLocalizationContext.localized(zhHans: "文件为空", en: "File is empty")
            )
        }

        // 前置安全检查：拒绝 DTD/ENTITY（XXE 防护）与外部资源协议
        let rawString = String(decoding: data, as: UTF8.self)
        let lowered = rawString.lowercased()
        if lowered.contains("<!entity") || lowered.contains("<!doctype") {
            throw SvgError.unsafeContent(
                AuraLocalizationContext.localized(
                    zhHans: "禁止包含 DOCTYPE 或外部实体声明（XXE 防护）",
                    en: "DOCTYPE and external entity declarations are disallowed (XXE protection)"
                )
            )
        }
        if lowered.contains("<script") || lowered.contains("<foreignobject") {
            throw SvgError.unsafeContent(
                AuraLocalizationContext.localized(
                    zhHans: "禁止包含 <script> 或 <foreignObject> 标签",
                    en: "<script> and <foreignObject> tags are disallowed"
                )
            )
        }

        let delegate = SvgXMLParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = false
        parser.shouldReportNamespacePrefixes = false
        parser.shouldResolveExternalEntities = false

        let ok = parser.parse()
        if let err = delegate.fatalError {
            throw err
        }
        if !ok {
            let line = parser.lineNumber
            let column = parser.columnNumber
            let zhLocation = line > 0 ? "（第 \(line) 行，第 \(max(1, column)) 列）" : ""
            let enLocation = line > 0 ? " (line \(line), column \(max(1, column)))" : ""
            let reason: String
            if let code = (parser.parserError as NSError?)?.code {
                reason = AuraLocalizationContext.localized(
                    zhHans: "XML 语法不完整或标签未闭合\(zhLocation)，错误码 \(code)",
                    en: "Incomplete XML syntax or unclosed tag\(enLocation), error code \(code)"
                )
            } else {
                reason = AuraLocalizationContext.localized(
                    zhHans: "无效 XML 结构\(zhLocation)",
                    en: "Invalid XML structure\(enLocation)"
                )
            }
            throw SvgError.malformedXML(reason)
        }
        return try delegate.buildDocument()
    }
}

// MARK: - XMLParser Delegate

private final class SvgXMLParserDelegate: NSObject, XMLParserDelegate {
    var fatalError: SvgError?

    private var elementCount = 0
    private var rootFound = false
    private var viewBox: CGRect?
    private var explicitWidth: CGFloat?
    private var explicitHeight: CGFloat?
    private var declaredHotspot: CGPoint?
    private var gradients: [String: SvgGradient] = [:]

    private struct GroupFrame {
        let transform: CGAffineTransform
        let style: SvgStyle
        var children: [SvgNode]
    }

    private struct GradientFrame {
        let id: String
        let isLinear: Bool
        let x1: CGFloat
        let y1: CGFloat
        let x2: CGFloat
        let y2: CGFloat
        let cx: CGFloat
        let cy: CGFloat
        let r: CGFloat
        let objectBoundingBox: Bool
        var stops: [SvgGradientStop]
    }

    private var groupStack: [GroupFrame] = []
    private var rootNodes: [SvgNode] = []
    private var activeGradient: GradientFrame?
    private var ignoredDepth = 0
    private var defsDepth = 0

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        if fatalError != nil {
            parser.abortParsing()
            return
        }

        elementCount += 1
        if elementCount > SvgParser.maxElementCount {
            fatalError = .tooManyElements(limit: SvgParser.maxElementCount)
            parser.abortParsing()
            return
        }

        let tag = localTagName(elementName).lowercased()

        if tag == "script" || tag == "foreignobject" {
            fatalError = .unsafeContent(
                AuraLocalizationContext.localized(
                    zhHans: "禁止包含 <\(tag)> 标签",
                    en: "<\(tag)> tag is disallowed"
                )
            )
            parser.abortParsing()
            return
        }

        // 检查属性中的外部引用或事件处理器
        for (rawKey, rawVal) in attributeDict {
            let key = rawKey.lowercased()
            let val = rawVal.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if key.hasPrefix("on") {
                fatalError = .unsafeContent(
                    AuraLocalizationContext.localized(
                        zhHans: "禁止包含脚本事件属性 \(rawKey)",
                        en: "Script event attribute \(rawKey) is disallowed"
                    )
                )
                parser.abortParsing()
                return
            }
            if key == "href" || key == "xlink:href" || key == "src" {
                if val.hasPrefix("http://") || val.hasPrefix("https://") || val.hasPrefix("file://") || val.hasPrefix("javascript:") || val.hasPrefix("data:") {
                    fatalError = .unsafeContent(
                        AuraLocalizationContext.localized(
                            zhHans: "禁止包含外部或脚本资源引用（\(rawKey)）",
                            en: "External or script resource references (\(rawKey)) are disallowed"
                        )
                    )
                    parser.abortParsing()
                    return
                }
            }
            if val.contains("javascript:") {
                fatalError = .unsafeContent(
                    AuraLocalizationContext.localized(
                        zhHans: "禁止包含 javascript: 引用",
                        en: "javascript: references are disallowed"
                    )
                )
                parser.abortParsing()
                return
            }
        }

        if ignoredDepth > 0 {
            ignoredDepth += 1
            return
        }

        if defsDepth > 0 {
            if tag == "defs" {
                defsDepth += 1
                return
            }
            if tag != "lineargradient" && tag != "radialgradient" && tag != "stop" {
                // <defs> 内的可绘制图形或模板子树不应直接渲染到画布上
                ignoredDepth = 1
                return
            }
        }

        switch tag {
        case "svg":
            rootFound = true
            if let vb = attributeDict["viewBox"].flatMap(Self.parseViewBox) {
                viewBox = vb
            }
            explicitWidth = attributeDict["width"].flatMap(Self.parseLength)
            explicitHeight = attributeDict["height"].flatMap(Self.parseLength)
            let hx = (attributeDict["data-hotspot-x"] ?? attributeDict["hotspot-x"]).flatMap(Self.parseLength)
            let hy = (attributeDict["data-hotspot-y"] ?? attributeDict["hotspot-y"]).flatMap(Self.parseLength)
            if let hx, let hy {
                declaredHotspot = CGPoint(x: hx, y: hy)
            }
            let style = Self.parseStyle(from: attributeDict)
            groupStack.append(GroupFrame(transform: .identity, style: style, children: []))

        case "defs":
            defsDepth += 1

        case "metadata", "title", "desc", "filter", "mask", "clippath", "style", "text":
            ignoredDepth = 1

        case "lineargradient":
            if let id = attributeDict["id"], !id.isEmpty {
                let units = attributeDict["gradientUnits"]?.lowercased()
                let isOBB = units != "userspaceonuse"
                activeGradient = GradientFrame(
                    id: id,
                    isLinear: true,
                    x1: Self.parseFraction(attributeDict["x1"], defaultValue: 0),
                    y1: Self.parseFraction(attributeDict["y1"], defaultValue: 0),
                    x2: Self.parseFraction(attributeDict["x2"], defaultValue: 1),
                    y2: Self.parseFraction(attributeDict["y2"], defaultValue: 0),
                    cx: 0.5, cy: 0.5, r: 0.5,
                    objectBoundingBox: isOBB,
                    stops: []
                )
            }

        case "radialgradient":
            if let id = attributeDict["id"], !id.isEmpty {
                let units = attributeDict["gradientUnits"]?.lowercased()
                let isOBB = units != "userspaceonuse"
                activeGradient = GradientFrame(
                    id: id,
                    isLinear: false,
                    x1: 0, y1: 0, x2: 1, y2: 0,
                    cx: Self.parseFraction(attributeDict["cx"], defaultValue: 0.5),
                    cy: Self.parseFraction(attributeDict["cy"], defaultValue: 0.5),
                    r: Self.parseFraction(attributeDict["r"], defaultValue: 0.5),
                    objectBoundingBox: isOBB,
                    stops: []
                )
            }

        case "stop":
            guard var grad = activeGradient else { return }
            let styleMap = Self.parseInlineStyle(attributeDict["style"])
            let offset = Self.parseFraction(attributeDict["offset"], defaultValue: 0)
            let colorStr = styleMap["stop-color"] ?? attributeDict["stop-color"] ?? "#000000"
            let opacity = (styleMap["stop-opacity"] ?? attributeDict["stop-opacity"]).flatMap(Self.parseLength) ?? 1
            let baseColor = Self.parseColor(colorStr) ?? .black
            let stopColor = SvgColor(r: baseColor.r, g: baseColor.g, b: baseColor.b, a: baseColor.a * min(max(opacity, 0), 1))
            grad.stops.append(SvgGradientStop(offset: min(max(offset, 0), 1), color: stopColor))
            activeGradient = grad

        case "g":
            if groupStack.count >= SvgParser.maxNestingDepth {
                fatalError = .nestingTooDeep(limit: SvgParser.maxNestingDepth)
                parser.abortParsing()
                return
            }
            let transform = Self.parseTransform(attributeDict["transform"])
            let style = Self.parseStyle(from: attributeDict)
            groupStack.append(GroupFrame(transform: transform, style: style, children: []))

        case "path":
            guard let d = attributeDict["d"], !d.isEmpty else { return }
            appendNode(.path(
                d: d,
                transform: Self.parseTransform(attributeDict["transform"]),
                style: Self.parseStyle(from: attributeDict)
            ))

        case "rect":
            let x = Self.parseLength(attributeDict["x"]) ?? 0
            let y = Self.parseLength(attributeDict["y"]) ?? 0
            let w = Self.parseLength(attributeDict["width"]) ?? 0
            let h = Self.parseLength(attributeDict["height"]) ?? 0
            guard w > 0, h > 0 else { return }
            let rxAttr = Self.parseLength(attributeDict["rx"])
            let ryAttr = Self.parseLength(attributeDict["ry"])
            let rx = rxAttr ?? ryAttr ?? 0
            let ry = ryAttr ?? rxAttr ?? 0
            appendNode(.rect(
                x: x, y: y, width: w, height: h, rx: rx, ry: ry,
                transform: Self.parseTransform(attributeDict["transform"]),
                style: Self.parseStyle(from: attributeDict)
            ))

        case "circle":
            let cx = Self.parseLength(attributeDict["cx"]) ?? 0
            let cy = Self.parseLength(attributeDict["cy"]) ?? 0
            let r = Self.parseLength(attributeDict["r"]) ?? 0
            guard r > 0 else { return }
            appendNode(.circle(
                cx: cx, cy: cy, r: r,
                transform: Self.parseTransform(attributeDict["transform"]),
                style: Self.parseStyle(from: attributeDict)
            ))

        case "ellipse":
            let cx = Self.parseLength(attributeDict["cx"]) ?? 0
            let cy = Self.parseLength(attributeDict["cy"]) ?? 0
            let rx = Self.parseLength(attributeDict["rx"]) ?? 0
            let ry = Self.parseLength(attributeDict["ry"]) ?? 0
            guard rx > 0, ry > 0 else { return }
            appendNode(.ellipse(
                cx: cx, cy: cy, rx: rx, ry: ry,
                transform: Self.parseTransform(attributeDict["transform"]),
                style: Self.parseStyle(from: attributeDict)
            ))

        case "line":
            let x1 = Self.parseLength(attributeDict["x1"]) ?? 0
            let y1 = Self.parseLength(attributeDict["y1"]) ?? 0
            let x2 = Self.parseLength(attributeDict["x2"]) ?? 0
            let y2 = Self.parseLength(attributeDict["y2"]) ?? 0
            appendNode(.line(
                x1: x1, y1: y1, x2: x2, y2: y2,
                transform: Self.parseTransform(attributeDict["transform"]),
                style: Self.parseStyle(from: attributeDict)
            ))

        case "polyline", "polygon":
            let pts = Self.parsePoints(attributeDict["points"])
            guard pts.count >= 2 else { return }
            appendNode(.polyline(
                points: pts,
                closed: tag == "polygon",
                transform: Self.parseTransform(attributeDict["transform"]),
                style: Self.parseStyle(from: attributeDict)
            ))

        default:
            break
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if ignoredDepth > 0 {
            ignoredDepth -= 1
            return
        }
        let tag = localTagName(elementName).lowercased()
        switch tag {
        case "defs":
            if defsDepth > 0 {
                defsDepth -= 1
            }

        case "lineargradient", "radialgradient":
            if let grad = activeGradient, !grad.stops.isEmpty {
                if grad.isLinear {
                    gradients[grad.id] = .linear(
                        x1: grad.x1, y1: grad.y1, x2: grad.x2, y2: grad.y2,
                        objectBoundingBox: grad.objectBoundingBox,
                        stops: grad.stops
                    )
                } else {
                    gradients[grad.id] = .radial(
                        cx: grad.cx, cy: grad.cy, r: grad.r,
                        objectBoundingBox: grad.objectBoundingBox,
                        stops: grad.stops
                    )
                }
            }
            activeGradient = nil

        case "g", "svg":
            guard let frame = groupStack.popLast() else { return }
            let groupNode = SvgNode.group(transform: frame.transform, style: frame.style, children: frame.children)
            if groupStack.isEmpty {
                rootNodes.append(groupNode)
            } else {
                groupStack[groupStack.count - 1].children.append(groupNode)
            }

        default:
            break
        }
    }

    func buildDocument() throws -> SvgFile {
        guard rootFound else {
            throw SvgError.malformedXML(
                AuraLocalizationContext.localized(zhHans: "缺少根元素 <svg>", en: "Missing root <svg> element")
            )
        }
        let hasDrawable = rootNodes.contains { $0.hasDrawableShape }
        guard hasDrawable else {
            throw SvgError.emptyGraphics
        }

        let resolvedViewBox: CGRect
        if let vb = viewBox, vb.width > 0, vb.height > 0 {
            resolvedViewBox = vb
        } else if let w = explicitWidth, let h = explicitHeight, w > 0, h > 0 {
            resolvedViewBox = CGRect(x: 0, y: 0, width: w, height: h)
        } else {
            resolvedViewBox = CGRect(x: 0, y: 0, width: 32, height: 32)
        }

        let defaultSize: Int
        if let w = explicitWidth, let h = explicitHeight {
            let maxExplicit = Int(max(w, h).rounded())
            if maxExplicit >= SvgFile.minLogicalSize && maxExplicit <= SvgFile.maxLogicalSize {
                defaultSize = maxExplicit
            } else {
                defaultSize = 32
            }
        } else {
            defaultSize = 32
        }

        return SvgFile(
            viewBox: resolvedViewBox,
            defaultLogicalSize: defaultSize,
            declaredHotspotInViewBox: declaredHotspot,
            gradients: gradients,
            nodes: rootNodes
        )
    }

    private func appendNode(_ node: SvgNode) {
        if groupStack.isEmpty {
            rootNodes.append(node)
        } else {
            groupStack[groupStack.count - 1].children.append(node)
        }
    }

    private func localTagName(_ name: String) -> String {
        if let colon = name.lastIndex(of: ":") {
            return String(name[name.index(after: colon)...])
        }
        return name
    }

    // MARK: - Attribute Parsers

    private static func parseViewBox(_ raw: String) -> CGRect? {
        let nums = parseNumberList(raw)
        guard nums.count == 4, nums[2] > 0, nums[3] > 0 else { return nil }
        return CGRect(x: nums[0], y: nums[1], width: nums[2], height: nums[3])
    }

    private static func parseLength(_ raw: String?) -> CGFloat? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasSuffix("%") else { return nil }
        let stripped = trimmed
            .replacingOccurrences(of: "px", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "pt", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let val = Double(stripped), val.isFinite else { return nil }
        return CGFloat(val)
    }

    private static func parseFraction(_ raw: String?, defaultValue: CGFloat) -> CGFloat {
        guard let raw else { return defaultValue }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("%"), let pct = Double(trimmed.dropLast()) {
            return CGFloat(pct / 100.0)
        }
        if let val = Double(trimmed), val.isFinite {
            return CGFloat(val)
        }
        return defaultValue
    }

    private static func parseInlineStyle(_ raw: String?) -> [String: String] {
        guard let raw else { return [:] }
        var map: [String: String] = [:]
        for decl in raw.split(separator: ";") {
            let parts = decl.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let val = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty && !val.isEmpty {
                map[key] = val
            }
        }
        return map
    }

    private static func parseStyle(from attrs: [String: String]) -> SvgStyle {
        let inline = parseInlineStyle(attrs["style"])
        func get(_ key: String) -> String? {
            inline[key] ?? attrs[key]
        }

        var style = SvgStyle()
        if let fillStr = get("fill") {
            style.fill = parsePaint(fillStr)
        }
        if let strokeStr = get("stroke") {
            style.stroke = parsePaint(strokeStr)
        }
        if let sw = parseLength(get("stroke-width")) {
            style.strokeWidth = max(0, sw)
        }
        if let cap = get("stroke-linecap")?.lowercased() {
            switch cap {
            case "round": style.strokeLineCap = .round
            case "square": style.strokeLineCap = .square
            default: style.strokeLineCap = .butt
            }
        }
        if let join = get("stroke-linejoin")?.lowercased() {
            switch join {
            case "round": style.strokeLineJoin = .round
            case "bevel": style.strokeLineJoin = .bevel
            default: style.strokeLineJoin = .miter
            }
        }
        if let ml = parseLength(get("stroke-miterlimit")) {
            style.strokeMiterLimit = max(1, ml)
        }
        if let op = parseLength(get("opacity")) {
            style.opacity = min(max(op, 0), 1)
        }
        if let fop = parseLength(get("fill-opacity")) {
            style.fillOpacity = min(max(fop, 0), 1)
        }
        if let sop = parseLength(get("stroke-opacity")) {
            style.strokeOpacity = min(max(sop, 0), 1)
        }
        if let fr = get("fill-rule")?.lowercased() {
            style.fillRuleEvenOdd = (fr == "evenodd")
        }
        return style
    }

    private static func parsePaint(_ raw: String) -> SvgPaint? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower == "none" || lower == "transparent" {
            return SvgPaint.none
        }
        if lower.hasPrefix("url("), lower.hasSuffix(")") {
            var inner = String(trimmed.dropFirst(4).dropLast())
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if inner.hasPrefix("#") {
                inner.removeFirst()
                return .url(inner)
            }
            return SvgPaint.none
        }
        if let color = parseColor(trimmed) {
            return .color(color)
        }
        return nil
    }

    private static func parseColor(_ raw: String) -> SvgColor? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed == "none" || trimmed == "transparent" {
            return .clear
        }
        if trimmed.hasPrefix("#") {
            let hex = String(trimmed.dropFirst())
            let chars = Array(hex)
            func hexByte(_ c1: Character, _ c2: Character) -> CGFloat? {
                guard let v = UInt8(String([c1, c2]), radix: 16) else { return nil }
                return CGFloat(v) / 255.0
            }
            if chars.count == 3,
               let r = hexByte(chars[0], chars[0]),
               let g = hexByte(chars[1], chars[1]),
               let b = hexByte(chars[2], chars[2]) {
                return SvgColor(r: r, g: g, b: b, a: 1)
            }
            if chars.count == 6,
               let r = hexByte(chars[0], chars[1]),
               let g = hexByte(chars[2], chars[3]),
               let b = hexByte(chars[4], chars[5]) {
                return SvgColor(r: r, g: g, b: b, a: 1)
            }
            if chars.count == 8,
               let r = hexByte(chars[0], chars[1]),
               let g = hexByte(chars[2], chars[3]),
               let b = hexByte(chars[4], chars[5]),
               let a = hexByte(chars[6], chars[7]) {
                return SvgColor(r: r, g: g, b: b, a: a)
            }
            return nil
        }

        if (trimmed.hasPrefix("rgb(") || trimmed.hasPrefix("rgba(")), trimmed.hasSuffix(")") {
            let startIdx = trimmed.index(trimmed.firstIndex(of: "(")!, offsetBy: 1)
            let inner = String(trimmed[startIdx..<trimmed.index(before: trimmed.endIndex)])
            let nums = parseNumberList(inner)
            if nums.count >= 3 {
                let a = nums.count >= 4 ? min(max(nums[3], 0), 1) : 1
                return SvgColor(
                    r: min(max(nums[0] / 255.0, 0), 1),
                    g: min(max(nums[1] / 255.0, 0), 1),
                    b: min(max(nums[2] / 255.0, 0), 1),
                    a: a
                )
            }
        }

        switch trimmed {
        case "black": return .black
        case "white": return .white
        case "red": return SvgColor(r: 1, g: 0, b: 0)
        case "green": return SvgColor(r: 0, g: 0.5, b: 0)
        case "lime": return SvgColor(r: 0, g: 1, b: 0)
        case "blue": return SvgColor(r: 0, g: 0, b: 1)
        case "yellow": return SvgColor(r: 1, g: 1, b: 0)
        case "cyan", "aqua": return SvgColor(r: 0, g: 1, b: 1)
        case "magenta", "fuchsia": return SvgColor(r: 1, g: 0, b: 1)
        case "gray", "grey": return SvgColor(r: 0.5, g: 0.5, b: 0.5)
        case "silver": return SvgColor(r: 0.75, g: 0.75, b: 0.75)
        case "orange": return SvgColor(r: 1, g: 0.647, b: 0)
        case "purple": return SvgColor(r: 0.5, g: 0, b: 0.5)
        case "pink": return SvgColor(r: 1, g: 0.753, b: 0.796)
        case "currentcolor": return .black
        default: return nil
        }
    }

    private static func parsePoints(_ raw: String?) -> [CGPoint] {
        guard let raw else { return [] }
        let nums = parseNumberList(raw)
        var points: [CGPoint] = []
        var i = 0
        while i + 1 < nums.count {
            points.append(CGPoint(x: nums[i], y: nums[i + 1]))
            i += 2
        }
        return points
    }

    private static func parseTransform(_ raw: String?) -> CGAffineTransform {
        guard let raw, !raw.isEmpty else { return .identity }
        let pattern = #"([a-zA-Z]+)\s*\(([^)]*)\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return .identity }
        let nsRange = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        let matches = regex.matches(in: raw, range: nsRange)

        var result = CGAffineTransform.identity
        for match in matches {
            guard match.numberOfRanges == 3,
                  let nameRange = Range(match.range(at: 1), in: raw),
                  let argsRange = Range(match.range(at: 2), in: raw) else { continue }
            let op = raw[nameRange].lowercased()
            let args = parseNumberList(String(raw[argsRange]))
            let step: CGAffineTransform
            switch op {
            case "translate":
                let tx = args.first ?? 0
                let ty = args.count > 1 ? args[1] : 0
                step = CGAffineTransform(translationX: tx, y: ty)
            case "scale":
                let sx = args.first ?? 1
                let sy = args.count > 1 ? args[1] : sx
                step = CGAffineTransform(scaleX: sx, y: sy)
            case "rotate":
                let deg = args.first ?? 0
                let rad = deg * .pi / 180.0
                if args.count >= 3 {
                    let cx = args[1]
                    let cy = args[2]
                    step = CGAffineTransform(translationX: cx, y: cy)
                        .rotated(by: rad)
                        .translatedBy(x: -cx, y: -cy)
                } else {
                    step = CGAffineTransform(rotationAngle: rad)
                }
            case "skewx":
                let deg = args.first ?? 0
                step = CGAffineTransform(a: 1, b: 0, c: tan(deg * .pi / 180.0), d: 1, tx: 0, ty: 0)
            case "skewy":
                let deg = args.first ?? 0
                step = CGAffineTransform(a: 1, b: tan(deg * .pi / 180.0), c: 0, d: 1, tx: 0, ty: 0)
            case "matrix":
                guard args.count == 6 else { continue }
                step = CGAffineTransform(a: args[0], b: args[1], c: args[2], d: args[3], tx: args[4], ty: args[5])
            default:
                continue
            }
            result = step.concatenating(result)
        }
        return result
    }

    private static func parseNumberList(_ raw: String) -> [CGFloat] {
        let pattern = #"[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        return regex.matches(in: raw, range: range).compactMap { match in
            guard let r = Range(match.range, in: raw), let val = Double(raw[r]), val.isFinite else {
                return nil
            }
            return CGFloat(val)
        }
    }
}

// MARK: - CoreGraphics Vector Renderer

public enum SvgRenderer {
    public static let maxRasterPixels = 512

    public static func render(_ file: SvgFile, logicalSize: Int? = nil, scale: Int = 1) throws -> CGImage {
        let clampedScale = max(1, min(scale, 4))
        let logical = file.logicalDimensions(for: logicalSize)
        let pixelWidth = min(maxRasterPixels, max(1, Int((logical.width * CGFloat(clampedScale)).rounded())))
        let pixelHeight = min(maxRasterPixels, max(1, Int((logical.height * CGFloat(clampedScale)).rounded())))

        guard let context = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: pixelWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw SvgError.renderFailed(
                AuraLocalizationContext.localized(
                    zhHans: "无法创建 CoreGraphics 渲染上下文",
                    en: "Failed to create CoreGraphics rendering context"
                )
            )
        }

        context.clear(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        context.interpolationQuality = .high

        // SVG 坐标系原点在左上角、Y 轴向下；将 CoreGraphics 左下角坐标系翻转为 SVG 坐标系
        context.translateBy(x: 0, y: CGFloat(pixelHeight))
        context.scaleBy(x: 1, y: -1)

        let scaleX = CGFloat(pixelWidth) / max(1, file.viewBox.width)
        let scaleY = CGFloat(pixelHeight) / max(1, file.viewBox.height)
        let uniformScale = min(scaleX, scaleY)
        let offsetX = (CGFloat(pixelWidth) - file.viewBox.width * uniformScale) / 2
        let offsetY = (CGFloat(pixelHeight) - file.viewBox.height * uniformScale) / 2

        context.translateBy(x: offsetX, y: offsetY)
        context.scaleBy(x: uniformScale, y: uniformScale)
        context.translateBy(x: -file.viewBox.minX, y: -file.viewBox.minY)

        for node in file.nodes {
            draw(node: node, in: context, parentStyle: .rootDefault, gradients: file.gradients)
        }

        guard let image = context.makeImage() else {
            throw SvgError.renderFailed(
                AuraLocalizationContext.localized(
                    zhHans: "无法生成矢量渲染图像",
                    en: "Failed to generate rasterized vector image"
                )
            )
        }
        return image
    }

    private static func draw(
        node: SvgNode,
        in ctx: CGContext,
        parentStyle: SvgStyle,
        gradients: [String: SvgGradient]
    ) {
        switch node {
        case .group(let transform, let style, let children):
            let resolved = style.merged(over: parentStyle)
            let groupOpacity = resolved.opacity ?? 1
            guard groupOpacity > 0 else { return }
            ctx.saveGState()
            if groupOpacity < 1 {
                ctx.setAlpha(groupOpacity)
                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            }
            ctx.concatenate(transform)
            for child in children {
                draw(node: child, in: ctx, parentStyle: resolved, gradients: gradients)
            }
            if groupOpacity < 1 {
                ctx.endTransparencyLayer()
            }
            ctx.restoreGState()

        case .path(let d, let transform, let style):
            let cgPath = SvgPathParser.parse(d)
            drawPath(cgPath, transform: transform, style: style.merged(over: parentStyle), in: ctx, gradients: gradients)

        case .rect(let x, let y, let w, let h, let rx, let ry, let transform, let style):
            let rect = CGRect(x: x, y: y, width: w, height: h)
            let cgPath: CGPath
            if rx > 0 || ry > 0 {
                let crx = min(rx, w / 2)
                let cry = min(ry, h / 2)
                cgPath = CGPath(roundedRect: rect, cornerWidth: crx, cornerHeight: cry, transform: nil)
            } else {
                cgPath = CGPath(rect: rect, transform: nil)
            }
            drawPath(cgPath, transform: transform, style: style.merged(over: parentStyle), in: ctx, gradients: gradients)

        case .circle(let cx, let cy, let r, let transform, let style):
            let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
            drawPath(CGPath(ellipseIn: rect, transform: nil), transform: transform, style: style.merged(over: parentStyle), in: ctx, gradients: gradients)

        case .ellipse(let cx, let cy, let rx, let ry, let transform, let style):
            let rect = CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)
            drawPath(CGPath(ellipseIn: rect, transform: nil), transform: transform, style: style.merged(over: parentStyle), in: ctx, gradients: gradients)

        case .line(let x1, let y1, let x2, let y2, let transform, let style):
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x1, y: y1))
            p.addLine(to: CGPoint(x: x2, y: y2))
            drawPath(p, transform: transform, style: style.merged(over: parentStyle), in: ctx, gradients: gradients)

        case .polyline(let points, let closed, let transform, let style):
            let p = CGMutablePath()
            p.move(to: points[0])
            for pt in points.dropFirst() {
                p.addLine(to: pt)
            }
            if closed { p.closeSubpath() }
            drawPath(p, transform: transform, style: style.merged(over: parentStyle), in: ctx, gradients: gradients)
        }
    }

    private static func drawPath(
        _ path: CGPath,
        transform: CGAffineTransform,
        style: SvgStyle,
        in ctx: CGContext,
        gradients: [String: SvgGradient]
    ) {
        let baseOpacity = style.opacity ?? 1
        guard baseOpacity > 0 else { return }

        ctx.saveGState()
        ctx.concatenate(transform)

        let evenOdd = style.fillRuleEvenOdd ?? false
        let fillOpacity = (style.fillOpacity ?? 1) * baseOpacity
        if let fill = style.fill, fillOpacity > 0 {
            switch fill {
            case .none:
                break
            case .color(let color):
                ctx.addPath(path)
                ctx.setFillColor(red: color.r, green: color.g, blue: color.b, alpha: color.a * fillOpacity)
                ctx.fillPath(using: evenOdd ? .evenOdd : .winding)
            case .url(let id):
                if let gradient = gradients[id] {
                    ctx.saveGState()
                    ctx.addPath(path)
                    if evenOdd {
                        ctx.clip(using: .evenOdd)
                    } else {
                        ctx.clip()
                    }
                    ctx.setAlpha(fillOpacity)
                    drawGradient(gradient, bounds: path.boundingBoxOfPath, in: ctx)
                    ctx.restoreGState()
                }
            }
        }

        let strokeOpacity = (style.strokeOpacity ?? 1) * baseOpacity
        let strokeWidth = style.strokeWidth ?? 1
        if let stroke = style.stroke, strokeOpacity > 0, strokeWidth > 0 {
            switch stroke {
            case .none:
                break
            case .color(let color):
                ctx.addPath(path)
                ctx.setStrokeColor(red: color.r, green: color.g, blue: color.b, alpha: color.a * strokeOpacity)
                ctx.setLineWidth(strokeWidth)
                ctx.setLineCap(style.strokeLineCap ?? .butt)
                ctx.setLineJoin(style.strokeLineJoin ?? .miter)
                ctx.setMiterLimit(style.strokeMiterLimit ?? 4)
                ctx.strokePath()
            case .url(let id):
                if let gradient = gradients[id] {
                    let stroked = path.copy(
                        strokingWithWidth: strokeWidth,
                        lineCap: style.strokeLineCap ?? .butt,
                        lineJoin: style.strokeLineJoin ?? .miter,
                        miterLimit: style.strokeMiterLimit ?? 4
                    )
                    ctx.saveGState()
                    ctx.addPath(stroked)
                    ctx.clip()
                    ctx.setAlpha(strokeOpacity)
                    drawGradient(gradient, bounds: stroked.boundingBoxOfPath, in: ctx)
                    ctx.restoreGState()
                }
            }
        }

        ctx.restoreGState()
    }

    private static func drawGradient(_ gradient: SvgGradient, bounds: CGRect, in ctx: CGContext) {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        switch gradient {
        case .linear(let x1, let y1, let x2, let y2, let obb, let stops):
            guard let cgGradient = makeCGGradient(stops: stops, colorSpace: colorSpace) else { return }
            let start = obb
                ? CGPoint(x: bounds.minX + x1 * bounds.width, y: bounds.minY + y1 * bounds.height)
                : CGPoint(x: x1, y: y1)
            let end = obb
                ? CGPoint(x: bounds.minX + x2 * bounds.width, y: bounds.minY + y2 * bounds.height)
                : CGPoint(x: x2, y: y2)
            ctx.drawLinearGradient(cgGradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

        case .radial(let cx, let cy, let r, let obb, let stops):
            guard let cgGradient = makeCGGradient(stops: stops, colorSpace: colorSpace) else { return }
            let center = obb
                ? CGPoint(x: bounds.minX + cx * bounds.width, y: bounds.minY + cy * bounds.height)
                : CGPoint(x: cx, y: cy)
            let radius = obb ? r * max(bounds.width, bounds.height) : r
            ctx.drawRadialGradient(
                cgGradient,
                startCenter: center,
                startRadius: 0,
                endCenter: center,
                endRadius: max(0.001, radius),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
    }

    private static func makeCGGradient(stops: [SvgGradientStop], colorSpace: CGColorSpace) -> CGGradient? {
        guard !stops.isEmpty else { return nil }
        let sorted = stops.sorted { $0.offset < $1.offset }
        var components: [CGFloat] = []
        var locations: [CGFloat] = []
        for stop in sorted {
            components.append(contentsOf: [stop.color.r, stop.color.g, stop.color.b, stop.color.a])
            locations.append(stop.offset)
        }
        return CGGradient(colorSpace: colorSpace, colorComponents: components, locations: locations, count: sorted.count)
    }
}

// MARK: - Full SVG Path (`d` attribute) Parser

private enum SvgPathParser {
    private struct Scanner {
        private let bytes: [UInt8]
        private(set) var index: Int = 0

        init(_ string: String) {
            self.bytes = Array(string.utf8)
        }

        var isAtEnd: Bool { index >= bytes.count }

        mutating func skipSeparators() {
            while index < bytes.count {
                let b = bytes[index]
                if b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D || b == 0x0C || b == 0x2C {
                    index += 1
                } else {
                    break
                }
            }
        }

        mutating func readCommand() -> Character? {
            skipSeparators()
            guard index < bytes.count else { return nil }
            let b = bytes[index]
            switch b {
            case 0x4D, 0x6D, // M m
                 0x4C, 0x6C, // L l
                 0x48, 0x68, // H h
                 0x56, 0x76, // V v
                 0x43, 0x63, // C c
                 0x53, 0x73, // S s
                 0x51, 0x71, // Q q
                 0x54, 0x74, // T t
                 0x41, 0x61, // A a
                 0x5A, 0x7A: // Z z
                index += 1
                return Character(UnicodeScalar(b))
            default:
                return nil
            }
        }

        /// 按 SVG 规范读取单个 1 字符弧线标志位（'0' 或 '1'），避免吞掉紧随其后的坐标数字（如 SVGO 输出 `a8 8 0 0116 0`）
        mutating func readFlag() -> Bool? {
            skipSeparators()
            guard index < bytes.count else { return nil }
            let b = bytes[index]
            if b == 0x30 {
                index += 1
                return false
            }
            if b == 0x31 {
                index += 1
                return true
            }
            return nil
        }

        mutating func readNumber() -> CGFloat? {
            skipSeparators()
            guard index < bytes.count else { return nil }
            let start = index

            if bytes[index] == 0x2B || bytes[index] == 0x2D { // + -
                index += 1
            }

            var hasDigits = false
            while index < bytes.count && bytes[index] >= 0x30 && bytes[index] <= 0x39 {
                hasDigits = true
                index += 1
            }
            if index < bytes.count && bytes[index] == 0x2E { // .
                index += 1
                while index < bytes.count && bytes[index] >= 0x30 && bytes[index] <= 0x39 {
                    hasDigits = true
                    index += 1
                }
            }
            guard hasDigits else {
                index = start
                return nil
            }

            if index < bytes.count && (bytes[index] == 0x65 || bytes[index] == 0x45) { // e E
                let expStart = index
                index += 1
                if index < bytes.count && (bytes[index] == 0x2B || bytes[index] == 0x2D) {
                    index += 1
                }
                var hasExpDigits = false
                while index < bytes.count && bytes[index] >= 0x30 && bytes[index] <= 0x39 {
                    hasExpDigits = true
                    index += 1
                }
                if !hasExpDigits {
                    index = expStart
                }
            }

            let slice = String(decoding: bytes[start..<index], as: UTF8.self)
            guard let val = Double(slice), val.isFinite else {
                index = start
                return nil
            }
            return CGFloat(val)
        }

        mutating func advanceOne() {
            if index < bytes.count {
                index += 1
            }
        }
    }

    static func parse(_ d: String) -> CGPath {
        let path = CGMutablePath()
        var scanner = Scanner(d)
        var command: Character = " "
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var lastCubicControl: CGPoint?
        var lastQuadControl: CGPoint?

        while !scanner.isAtEnd {
            scanner.skipSeparators()
            if scanner.isAtEnd { break }

            let readNewCommand: Bool
            if let c = scanner.readCommand() {
                command = c
                readNewCommand = true
            } else {
                readNewCommand = false
            }

            let beforeParams = scanner.index
            switch command {
            case "M", "m":
                guard let x = scanner.readNumber(), let y = scanner.readNumber() else { break }
                let target = command == "m" ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.move(to: target)
                current = target
                subpathStart = target
                lastCubicControl = nil
                lastQuadControl = nil
                command = (command == "m") ? "l" : "L"

            case "L", "l":
                guard let x = scanner.readNumber(), let y = scanner.readNumber() else { break }
                let target = command == "l" ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.addLine(to: target)
                current = target
                lastCubicControl = nil
                lastQuadControl = nil

            case "H", "h":
                guard let x = scanner.readNumber() else { break }
                let target = CGPoint(x: command == "h" ? current.x + x : x, y: current.y)
                path.addLine(to: target)
                current = target
                lastCubicControl = nil
                lastQuadControl = nil

            case "V", "v":
                guard let y = scanner.readNumber() else { break }
                let target = CGPoint(x: current.x, y: command == "v" ? current.y + y : y)
                path.addLine(to: target)
                current = target
                lastCubicControl = nil
                lastQuadControl = nil

            case "C", "c":
                guard let x1 = scanner.readNumber(), let y1 = scanner.readNumber(),
                      let x2 = scanner.readNumber(), let y2 = scanner.readNumber(),
                      let x = scanner.readNumber(), let y = scanner.readNumber() else { break }
                let isRel = command == "c"
                let c1 = isRel ? CGPoint(x: current.x + x1, y: current.y + y1) : CGPoint(x: x1, y: y1)
                let c2 = isRel ? CGPoint(x: current.x + x2, y: current.y + y2) : CGPoint(x: x2, y: y2)
                let end = isRel ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.addCurve(to: end, control1: c1, control2: c2)
                lastCubicControl = c2
                lastQuadControl = nil
                current = end

            case "S", "s":
                guard let x2 = scanner.readNumber(), let y2 = scanner.readNumber(),
                      let x = scanner.readNumber(), let y = scanner.readNumber() else { break }
                let isRel = command == "s"
                let c1 = lastCubicControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let c2 = isRel ? CGPoint(x: current.x + x2, y: current.y + y2) : CGPoint(x: x2, y: y2)
                let end = isRel ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.addCurve(to: end, control1: c1, control2: c2)
                lastCubicControl = c2
                lastQuadControl = nil
                current = end

            case "Q", "q":
                guard let x1 = scanner.readNumber(), let y1 = scanner.readNumber(),
                      let x = scanner.readNumber(), let y = scanner.readNumber() else { break }
                let isRel = command == "q"
                let c1 = isRel ? CGPoint(x: current.x + x1, y: current.y + y1) : CGPoint(x: x1, y: y1)
                let end = isRel ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.addQuadCurve(to: end, control: c1)
                lastQuadControl = c1
                lastCubicControl = nil
                current = end

            case "T", "t":
                guard let x = scanner.readNumber(), let y = scanner.readNumber() else { break }
                let isRel = command == "t"
                let c1 = lastQuadControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let end = isRel ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.addQuadCurve(to: end, control: c1)
                lastQuadControl = c1
                lastCubicControl = nil
                current = end

            case "A", "a":
                guard let rx = scanner.readNumber(), let ry = scanner.readNumber(),
                      let rotation = scanner.readNumber(),
                      let largeArc = scanner.readFlag(), let sweep = scanner.readFlag(),
                      let x = scanner.readNumber(), let y = scanner.readNumber() else { break }
                let end = command == "a" ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                addSvgArc(
                    to: path,
                    from: current,
                    to: end,
                    rx: abs(rx),
                    ry: abs(ry),
                    xAxisRotationDegrees: rotation,
                    largeArc: largeArc,
                    sweep: sweep
                )
                current = end
                lastCubicControl = nil
                lastQuadControl = nil

            case "Z", "z":
                path.closeSubpath()
                current = subpathStart
                lastCubicControl = nil
                lastQuadControl = nil

            default:
                scanner.advanceOne()
            }

            if !readNewCommand && scanner.index == beforeParams {
                scanner.advanceOne()
            }
        }
        return path
    }

    /// W3C SVG 1.1 F.6.5 endpoint-to-center arc conversion approximated with cubic Bézier segments
    private static func addSvgArc(
        to path: CGMutablePath,
        from p0: CGPoint,
        to p1: CGPoint,
        rx rawRx: CGFloat,
        ry rawRy: CGFloat,
        xAxisRotationDegrees: CGFloat,
        largeArc: Bool,
        sweep: Bool
    ) {
        if p0 == p1 { return }
        guard rawRx > 0 && rawRy > 0 else {
            path.addLine(to: p1)
            return
        }

        let phi = xAxisRotationDegrees * .pi / 180.0
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)

        let dx2 = (p0.x - p1.x) / 2.0
        let dy2 = (p0.y - p1.y) / 2.0
        let x1p = cosPhi * dx2 + sinPhi * dy2
        let y1p = -sinPhi * dx2 + cosPhi * dy2

        var rx = rawRx
        var ry = rawRy
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 {
            let root = sqrt(lambda)
            rx *= root
            ry *= root
        }

        let rxSq = rx * rx
        let rySq = ry * ry
        let x1pSq = x1p * x1p
        let y1pSq = y1p * y1p

        let num = max(0, rxSq * rySq - rxSq * y1pSq - rySq * x1pSq)
        let den = rxSq * y1pSq + rySq * x1pSq
        let coef = (largeArc == sweep ? -1.0 : 1.0) * (den > 0 ? sqrt(num / den) : 0)
        let cxp = coef * (rx * y1p / ry)
        let cyp = coef * (-ry * x1p / rx)

        let cx = cosPhi * cxp - sinPhi * cyp + (p0.x + p1.x) / 2.0
        let cy = sinPhi * cxp + cosPhi * cyp + (p0.y + p1.y) / 2.0

        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let mag = sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy))
            let cosVal = min(max(mag > 0 ? dot / mag : 1, -1), 1)
            let sign: CGFloat = (ux * vy - uy * vx) < 0 ? -1 : 1
            return sign * acos(cosVal)
        }

        let ux = (x1p - cxp) / rx
        let uy = (y1p - cyp) / ry
        let vx = (-x1p - cxp) / rx
        let vy = (-y1p - cyp) / ry

        let startAngle = angle(1, 0, ux, uy)
        var deltaAngle = angle(ux, uy, vx, vy)
        if !sweep && deltaAngle > 0 {
            deltaAngle -= 2 * .pi
        } else if sweep && deltaAngle < 0 {
            deltaAngle += 2 * .pi
        }

        let segments = max(1, Int(ceil(abs(deltaAngle) / (.pi / 2.0))))
        let delta = deltaAngle / CGFloat(segments)
        let alpha = (4.0 / 3.0) * tan(delta / 4.0)

        for seg in 0..<segments {
            let t1 = startAngle + CGFloat(seg) * delta
            let t2 = t1 + delta
            let cos1 = cos(t1), sin1 = sin(t1)
            let cos2 = cos(t2), sin2 = sin(t2)

            let e1x = cos1 - alpha * sin1
            let e1y = sin1 + alpha * cos1
            let e2x = cos2 + alpha * sin2
            let e2y = sin2 - alpha * cos2

            func map(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                let px = rx * x
                let py = ry * y
                return CGPoint(
                    x: cosPhi * px - sinPhi * py + cx,
                    y: sinPhi * px + cosPhi * py + cy
                )
            }

            path.addCurve(to: map(cos2, sin2), control1: map(e1x, e1y), control2: map(e2x, e2y))
        }
    }
}
