import CoreFoundation
import Foundation

public struct AccessibilityPointerConflict: Equatable, Sendable {
    public let hasCustomFill: Bool
    public let hasCustomOutline: Bool

    public init(hasCustomFill: Bool, hasCustomOutline: Bool) {
        self.hasCustomFill = hasCustomFill
        self.hasCustomOutline = hasCustomOutline
    }

    public var isConflicting: Bool {
        hasCustomFill || hasCustomOutline
    }

    public var summaryMessage: String {
        AuraLocalizationContext.localized(
            zhHans: "检测到系统“辅助功能 → 显示 → 指针”配置了自定义颜色，这可能导致自定义光标仅在 Dock 悬停时生效。建议在系统设置中点击“还原颜色”后重新检测。",
            en: "Custom pointer colors are configured in System Settings → Accessibility → Display → Pointer, which may restrict custom cursors to Dock hover only. Click \"Reset Colors\" in System Settings and check again."
        )
    }
}

public enum AccessibilityPointerDetector {
    public static let domain = "com.apple.universalaccess"
    public static let primarySettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.universalaccess?Seeing_Display")!
    public static let fallbackSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.universalaccess")!

    /// 通过 CFPreferences 只读同步检测系统辅助功能自定义指针填充色/轮廓色（零 TCC，规避进程内缓存滞后）。
    public static func detectCurrentSystem() -> AccessibilityPointerConflict? {
        let domainRef = domain as CFString
        CFPreferencesAppSynchronize(domainRef)
        let fillDict = CFPreferencesCopyAppValue("cursorFill" as CFString, domainRef) as? [String: Any]
        let outlineDict = CFPreferencesCopyAppValue("cursorOutline" as CFString, domainRef) as? [String: Any]
        return detect(fillColorDict: fillDict, outlineColorDict: outlineDict)
    }

    /// 纯函数判定逻辑，支持单元测试注入字典。
    /// macOS 默认指针配色为黑填充 (0, 0, 0, 1) 与白轮廓 (1, 1, 1, 1)。
    public static func detect(
        fillColorDict: [String: Any]?,
        outlineColorDict: [String: Any]?
    ) -> AccessibilityPointerConflict? {
        let customFill = isColorDeviating(fillColorDict, defaultR: 0, defaultG: 0, defaultB: 0, defaultA: 1)
        let customOutline = isColorDeviating(outlineColorDict, defaultR: 1, defaultG: 1, defaultB: 1, defaultA: 1)
        guard customFill || customOutline else { return nil }
        return AccessibilityPointerConflict(hasCustomFill: customFill, hasCustomOutline: customOutline)
    }

    private static func isColorDeviating(
        _ dict: [String: Any]?,
        defaultR: Double,
        defaultG: Double,
        defaultB: Double,
        defaultA: Double
    ) -> Bool {
        guard let dict else { return false }
        guard let r = extractComponent(dict["red"]),
              let g = extractComponent(dict["green"]),
              let b = extractComponent(dict["blue"]) else {
            return false
        }
        let a = extractComponent(dict["alpha"]) ?? 1.0
        guard r.isFinite, g.isFinite, b.isFinite, a.isFinite else {
            return false
        }
        let tolerance = 0.05
        return abs(r - defaultR) > tolerance
            || abs(g - defaultG) > tolerance
            || abs(b - defaultB) > tolerance
            || abs(a - defaultA) > tolerance
    }

    private static func extractComponent(_ value: Any?) -> Double? {
        if let num = value as? NSNumber {
            return num.doubleValue
        }
        if let d = value as? Double {
            return d
        }
        return nil
    }
}
