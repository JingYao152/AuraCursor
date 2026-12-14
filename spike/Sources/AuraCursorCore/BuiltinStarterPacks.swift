import Foundation

public struct BuiltinStarterCursor: Identifiable, Sendable {
    public let id: String
    public let role: CursorRole
    public let fileName: String
    public let svgData: Data

    public init(packID: String, role: CursorRole, fileName: String, svgMarkup: String) {
        self.id = "\(packID)-\(role.rawValue)"
        self.role = role
        self.fileName = fileName
        self.svgData = Data(svgMarkup.utf8)
    }
}

public struct BuiltinStarterPack: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let schemeName: String
    public let subtitle: String
    public let cursors: [BuiltinStarterCursor]
}

public enum BuiltinStarterPacks {
    private static let lightCursors = makeCursors(
        id: "aura-studio-light",
        fill: "#FFFFFF",
        stroke: "#14181F",
        accent: "#2F7CF6"
    )

    private static let darkCursors = makeCursors(
        id: "aura-studio-dark",
        fill: "#14181F",
        stroke: "#FFFFFF",
        accent: "#8B5CF6"
    )

    public static var light: BuiltinStarterPack {
        BuiltinStarterPack(
            id: "aura-studio-light",
            name: "Aura Studio Light",
            schemeName: AuraLocalizationContext.localized(
                zhHans: "内置浅色矢量",
                en: "Built-in Light Vector"
            ),
            subtitle: AuraLocalizationContext.localized(
                zhHans: "纯白高对比指针，适配深色或彩色壁纸",
                en: "Crisp white high-contrast pointers for dark or colorful wallpapers"
            ),
            cursors: lightCursors
        )
    }

    public static var dark: BuiltinStarterPack {
        BuiltinStarterPack(
            id: "aura-studio-dark",
            name: "Aura Studio Dark",
            schemeName: AuraLocalizationContext.localized(
                zhHans: "内置深色矢量",
                en: "Built-in Dark Vector"
            ),
            subtitle: AuraLocalizationContext.localized(
                zhHans: "曜石深色指针，适配浅色与高亮度工作区",
                en: "Obsidian dark pointers for bright and light-mode workspaces"
            ),
            cursors: darkCursors
        )
    }

    public static var all: [BuiltinStarterPack] {
        [light, dark]
    }

    private static func makeCursors(
        id: String,
        fill: String,
        stroke: String,
        accent: String
    ) -> [BuiltinStarterCursor] {
        let arrowSVG = """
        <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" data-hotspot-x="4" data-hotspot-y="3">
          <path d="M 4 3 L 4 25 L 10 19 L 14.5 28 L 18 26.2 L 13.5 17.5 L 22 17.5 Z" fill="\(fill)" stroke="\(stroke)" stroke-width="1.8" stroke-linejoin="round"/>
          <circle cx="9.5" cy="14" r="1.4" fill="\(accent)"/>
        </svg>
        """

        let ibeamSVG = """
        <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" data-hotspot-x="16" data-hotspot-y="16">
          <path d="M 11 5 L 21 5 M 11 27 L 21 27 M 16 5 L 16 27" fill="none" stroke="\(stroke)" stroke-width="4.2" stroke-linecap="round"/>
          <path d="M 11.5 5 L 20.5 5 M 11.5 27 L 20.5 27 M 16 5 L 16 27" fill="none" stroke="\(fill)" stroke-width="2" stroke-linecap="round"/>
          <circle cx="16" cy="16" r="1.8" fill="\(accent)"/>
        </svg>
        """

        let handSVG = """
        <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" data-hotspot-x="12" data-hotspot-y="4">
          <path d="M 12 4 C 13.6 4 14.8 5.2 14.8 6.8 L 14.8 13 L 16.5 12.2 C 18 11.6 19.6 12.4 20.2 13.8 L 21.8 14.2 C 23.2 14.6 24.2 15.8 24.2 17.4 L 24.2 21.5 C 24.2 25.4 21 28 16.8 28 L 13.8 28 C 10.6 28 8.2 25.8 7.4 22.8 L 5.8 17.4 C 5.3 15.8 6.4 14.2 8 14.2 C 9.2 14.2 10 14.9 10.5 15.8 L 10.5 6.8 C 10.5 5.2 11.2 4 12 4 Z" fill="\(fill)" stroke="\(stroke)" stroke-width="1.8" stroke-linejoin="round"/>
          <circle cx="12.6" cy="7.2" r="1.3" fill="\(accent)"/>
        </svg>
        """

        let crossSVG = """
        <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" data-hotspot-x="16" data-hotspot-y="16">
          <path d="M 16 4 L 16 12 M 16 20 L 16 28 M 4 16 L 12 16 M 20 16 L 28 16" fill="none" stroke="\(stroke)" stroke-width="4" stroke-linecap="round"/>
          <path d="M 16 4.5 L 16 12 M 16 20 L 16 27.5 M 4.5 16 L 12 16 M 20 16 L 27.5 16" fill="none" stroke="\(fill)" stroke-width="1.8" stroke-linecap="round"/>
          <circle cx="16" cy="16" r="2.2" fill="\(accent)" stroke="\(stroke)" stroke-width="1"/>
        </svg>
        """

        let moveSVG = """
        <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" data-hotspot-x="16" data-hotspot-y="16">
          <path d="M 16 3 L 20.5 8 L 17.6 8 L 17.6 14.4 L 24 14.4 L 24 11.5 L 29 16 L 24 20.5 L 24 17.6 L 17.6 17.6 L 17.6 24 L 20.5 24 L 16 29 L 11.5 24 L 14.4 24 L 14.4 17.6 L 8 17.6 L 8 20.5 L 3 16 L 8 11.5 L 8 14.4 L 14.4 14.4 L 14.4 8 L 11.5 8 Z" fill="\(fill)" stroke="\(stroke)" stroke-width="1.6" stroke-linejoin="round"/>
          <circle cx="16" cy="16" r="1.8" fill="\(accent)"/>
        </svg>
        """

        let prefix = id == "aura-studio-light" ? "aura-light" : "aura-dark"
        return [
            BuiltinStarterCursor(packID: id, role: .arrow, fileName: "\(prefix)-arrow.svg", svgMarkup: arrowSVG),
            BuiltinStarterCursor(packID: id, role: .ibeam, fileName: "\(prefix)-ibeam.svg", svgMarkup: ibeamSVG),
            BuiltinStarterCursor(packID: id, role: .hand, fileName: "\(prefix)-hand.svg", svgMarkup: handSVG),
            BuiltinStarterCursor(packID: id, role: .cross, fileName: "\(prefix)-cross.svg", svgMarkup: crossSVG),
            BuiltinStarterCursor(packID: id, role: .sizeAll, fileName: "\(prefix)-move.svg", svgMarkup: moveSVG)
        ]
    }
}
