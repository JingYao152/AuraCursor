import Foundation

public enum CursorRole: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case arrow
    case help
    case appStarting
    case wait
    case cross
    case ibeam
    case handwriting
    case no
    case sizeNS
    case sizeWE
    case sizeNWSE
    case sizeNESW
    case sizeAll
    case upArrow
    case hand
    case pin
    case person

    public var displayName: String {
        switch self {
        case .arrow:
            return AuraLocalizationContext.localized(zhHans: "常规选择（箭头）", en: "Normal Select (Arrow)")
        case .help:
            return AuraLocalizationContext.localized(zhHans: "帮助选择", en: "Help Select")
        case .appStarting:
            return AuraLocalizationContext.localized(zhHans: "后台运行", en: "Working in Background")
        case .wait:
            return AuraLocalizationContext.localized(zhHans: "等待", en: "Busy")
        case .cross:
            return AuraLocalizationContext.localized(zhHans: "精确选择", en: "Precision Select")
        case .ibeam:
            return AuraLocalizationContext.localized(zhHans: "文本选择", en: "Text Select")
        case .handwriting:
            return AuraLocalizationContext.localized(zhHans: "手写", en: "Handwriting")
        case .no:
            return AuraLocalizationContext.localized(zhHans: "不可用", en: "Unavailable")
        case .sizeNS:
            return AuraLocalizationContext.localized(zhHans: "垂直调整", en: "Vertical Resize")
        case .sizeWE:
            return AuraLocalizationContext.localized(zhHans: "水平调整", en: "Horizontal Resize")
        case .sizeNWSE:
            return AuraLocalizationContext.localized(zhHans: "对角线调整 1", en: "Diagonal Resize 1")
        case .sizeNESW:
            return AuraLocalizationContext.localized(zhHans: "对角线调整 2", en: "Diagonal Resize 2")
        case .sizeAll:
            return AuraLocalizationContext.localized(zhHans: "移动", en: "Move")
        case .upArrow:
            return AuraLocalizationContext.localized(zhHans: "候选选择", en: "Alternate Select")
        case .hand:
            return AuraLocalizationContext.localized(zhHans: "链接选择（手型）", en: "Link Select (Hand)")
        case .pin:
            return AuraLocalizationContext.localized(zhHans: "位置选择", en: "Location Select")
        case .person:
            return AuraLocalizationContext.localized(zhHans: "人员选择", en: "Person Select")
        }
    }

    public var shortBadgeName: String {
        switch self {
        case .arrow:
            return AuraLocalizationContext.localized(zhHans: "箭头", en: "Arrow")
        case .help:
            return AuraLocalizationContext.localized(zhHans: "帮助", en: "Help")
        case .appStarting:
            return AuraLocalizationContext.localized(zhHans: "后台", en: "Background")
        case .wait:
            return AuraLocalizationContext.localized(zhHans: "等待", en: "Busy")
        case .cross:
            return AuraLocalizationContext.localized(zhHans: "十字", en: "Cross")
        case .ibeam:
            return AuraLocalizationContext.localized(zhHans: "文本", en: "Text")
        case .handwriting:
            return AuraLocalizationContext.localized(zhHans: "手写", en: "Pen")
        case .no:
            return AuraLocalizationContext.localized(zhHans: "禁止", en: "No")
        case .sizeNS:
            return AuraLocalizationContext.localized(zhHans: "上下", en: "Resize V")
        case .sizeWE:
            return AuraLocalizationContext.localized(zhHans: "左右", en: "Resize H")
        case .sizeNWSE:
            return AuraLocalizationContext.localized(zhHans: "斜向1", en: "Diag 1")
        case .sizeNESW:
            return AuraLocalizationContext.localized(zhHans: "斜向2", en: "Diag 2")
        case .sizeAll:
            return AuraLocalizationContext.localized(zhHans: "移动", en: "Move")
        case .upArrow:
            return AuraLocalizationContext.localized(zhHans: "向上", en: "Up")
        case .hand:
            return AuraLocalizationContext.localized(zhHans: "手型", en: "Hand")
        case .pin:
            return AuraLocalizationContext.localized(zhHans: "位置", en: "Pin")
        case .person:
            return AuraLocalizationContext.localized(zhHans: "人员", en: "Person")
        }
    }

    /// macOS CGS 私有光标键名规格
    public struct CGSKeySpec: Equatable, Sendable {
        public let primary: String
        public let sVariant: String?

        public init(primary: String, sVariant: String? = nil) {
            self.primary = primary
            self.sVariant = sVariant
        }
    }

    /// 公开 Beta 核心可应用角色（箭头 / 文本 / 手型）
    public static let coreApplicableRoles: [CursorRole] = [.arrow, .ibeam, .hand]

    /// v1.1 全部具备 macOS 原生 CGS 系统光标键的可应用角色（共 13 个，按常用优先级排序）
    public static let systemApplicableRoles: [CursorRole] = [
        .arrow, .ibeam, .hand,
        .wait, .appStarting, .help, .cross, .no,
        .sizeNS, .sizeWE, .sizeNWSE, .sizeNESW, .sizeAll
    ]

    /// 角色对应的 macOS CGS 系统光标键名；无原生对应键的 Windows 专属角色返回 nil
    public var cgsKeySpec: CGSKeySpec? {
        switch self {
        case .arrow:
            return CGSKeySpec(primary: "com.apple.coregraphics.Arrow", sVariant: "com.apple.coregraphics.ArrowS")
        case .ibeam:
            return CGSKeySpec(primary: "com.apple.coregraphics.IBeam", sVariant: "com.apple.coregraphics.IBeamS")
        case .hand:
            return CGSKeySpec(primary: "com.apple.cursor.13")
        case .wait:
            return CGSKeySpec(primary: "com.apple.coregraphics.Wait")
        case .appStarting:
            return CGSKeySpec(primary: "com.apple.cursor.4")
        case .help:
            return CGSKeySpec(primary: "com.apple.cursor.40")
        case .cross:
            return CGSKeySpec(primary: "com.apple.cursor.20")
        case .no:
            return CGSKeySpec(primary: "com.apple.cursor.3")
        case .sizeNS:
            return CGSKeySpec(primary: "com.apple.cursor.32")
        case .sizeWE:
            return CGSKeySpec(primary: "com.apple.cursor.28")
        case .sizeNWSE:
            return CGSKeySpec(primary: "com.apple.cursor.34")
        case .sizeNESW:
            return CGSKeySpec(primary: "com.apple.cursor.30")
        case .sizeAll:
            return CGSKeySpec(primary: "com.apple.cursor.39")
        case .handwriting, .upArrow, .pin, .person:
            return nil
        }
    }

    /// 是否为公开 Beta 核心角色（箭头 / 文本 / 手型）
    public var isCoreApplicable: Bool {
        switch self {
        case .arrow, .ibeam, .hand:
            return true
        default:
            return false
        }
    }

    /// 是否具备 macOS 原生 CGS 系统光标映射并支持系统级应用（共 13 个角色）
    public var isSystemApplicable: Bool {
        cgsKeySpec != nil
    }

    /// 左撇子水平镜像模式白名单：仅对具有左右手朝向的角色翻转，明确排除对角线调整与对称角色
    public var shouldMirrorInLeftHandedMode: Bool {
        switch self {
        case .arrow, .help, .appStarting, .hand, .handwriting, .pin, .person:
            return true
        case .ibeam, .wait, .cross, .no, .sizeNS, .sizeWE, .sizeNWSE, .sizeNESW, .sizeAll, .upArrow:
            return false
        }
    }

    /// 向后兼容别名：现覆盖全部 13 个具备 macOS 原生 CGS 映射的可应用角色
    public var isApplicableInMVP: Bool {
        isSystemApplicable
    }

    /// 底部操作栏“应用”按钮目标文案
    public var applyActionTitle: String {
        switch self {
        case .arrow:
            return AuraLocalizationContext.localized(zhHans: "应用到系统箭头", en: "Apply to System Arrow")
        case .ibeam:
            return AuraLocalizationContext.localized(zhHans: "应用到系统文本光标", en: "Apply to System Text Cursor")
        case .hand:
            return AuraLocalizationContext.localized(zhHans: "应用到系统手型光标", en: "Apply to System Hand Cursor")
        case .wait:
            return AuraLocalizationContext.localized(zhHans: "应用到系统等待光标", en: "Apply to System Busy Cursor")
        case .appStarting:
            return AuraLocalizationContext.localized(zhHans: "应用到系统后台运行光标", en: "Apply to System Background Cursor")
        case .help:
            return AuraLocalizationContext.localized(zhHans: "应用到系统帮助光标", en: "Apply to System Help Cursor")
        case .cross:
            return AuraLocalizationContext.localized(zhHans: "应用到系统十字光标", en: "Apply to System Crosshair Cursor")
        case .no:
            return AuraLocalizationContext.localized(zhHans: "应用到系统禁止光标", en: "Apply to System Unavailable Cursor")
        case .sizeNS:
            return AuraLocalizationContext.localized(zhHans: "应用到系统垂直调整光标", en: "Apply to System Vertical Resize")
        case .sizeWE:
            return AuraLocalizationContext.localized(zhHans: "应用到系统水平调整光标", en: "Apply to System Horizontal Resize")
        case .sizeNWSE:
            return AuraLocalizationContext.localized(zhHans: "应用到系统对角线调整 1", en: "Apply to System Diagonal Resize 1")
        case .sizeNESW:
            return AuraLocalizationContext.localized(zhHans: "应用到系统对角线调整 2", en: "Apply to System Diagonal Resize 2")
        case .sizeAll:
            return AuraLocalizationContext.localized(zhHans: "应用到系统移动光标", en: "Apply to System Move Cursor")
        case .handwriting, .upArrow, .pin, .person:
            return AuraLocalizationContext.localized(zhHans: "macOS 无对应系统光标", en: "No Equivalent macOS System Cursor")
        }
    }

    /// 恢复单个角色时的按钮文案
    public var restoreActionTitle: String {
        switch self {
        case .arrow:
            return AuraLocalizationContext.localized(zhHans: "恢复系统箭头", en: "Restore System Arrow")
        case .ibeam:
            return AuraLocalizationContext.localized(zhHans: "恢复文本光标", en: "Restore Text Cursor")
        case .hand:
            return AuraLocalizationContext.localized(zhHans: "恢复手型光标", en: "Restore Hand Cursor")
        case .wait:
            return AuraLocalizationContext.localized(zhHans: "恢复等待光标", en: "Restore Busy Cursor")
        case .appStarting:
            return AuraLocalizationContext.localized(zhHans: "恢复后台运行光标", en: "Restore Background Cursor")
        case .help:
            return AuraLocalizationContext.localized(zhHans: "恢复帮助光标", en: "Restore Help Cursor")
        case .cross:
            return AuraLocalizationContext.localized(zhHans: "恢复十字光标", en: "Restore Crosshair Cursor")
        case .no:
            return AuraLocalizationContext.localized(zhHans: "恢复禁止光标", en: "Restore Unavailable Cursor")
        case .sizeNS:
            return AuraLocalizationContext.localized(zhHans: "恢复垂直调整光标", en: "Restore Vertical Resize")
        case .sizeWE:
            return AuraLocalizationContext.localized(zhHans: "恢复水平调整光标", en: "Restore Horizontal Resize")
        case .sizeNWSE:
            return AuraLocalizationContext.localized(zhHans: "恢复对角线调整 1", en: "Restore Diagonal Resize 1")
        case .sizeNESW:
            return AuraLocalizationContext.localized(zhHans: "恢复对角线调整 2", en: "Restore Diagonal Resize 2")
        case .sizeAll:
            return AuraLocalizationContext.localized(zhHans: "恢复移动光标", en: "Restore Move Cursor")
        case .handwriting, .upArrow, .pin, .person:
            return AuraLocalizationContext.localized(zhHans: "恢复系统光标", en: "Restore System Cursor")
        }
    }

    /// 同包多角色共用同一光标文件时的保留优先级（数值越小越优先）
    public var priority: Int {
        switch self {
        case .arrow: return 0
        case .hand: return 1
        case .ibeam: return 2
        case .wait: return 3
        case .appStarting: return 4
        case .help: return 5
        case .cross: return 6
        case .no: return 7
        case .sizeNS: return 8
        case .sizeWE: return 9
        case .sizeNWSE: return 10
        case .sizeNESW: return 11
        case .sizeAll: return 12
        case .upArrow: return 13
        case .handwriting: return 14
        case .pin: return 15
        case .person: return 16
        }
    }

    /// Windows `Control Panel\Cursors\Schemes` 标准 17 槽位顺序映射
    public static func fromSchemeSlot(_ index: Int) -> CursorRole? {
        switch index {
        case 0: return .arrow
        case 1: return .help
        case 2: return .appStarting
        case 3: return .wait
        case 4: return .cross
        case 5: return .ibeam
        case 6: return .handwriting
        case 7: return .no
        case 8: return .sizeNS
        case 9: return .sizeWE
        case 10: return .sizeNWSE
        case 11: return .sizeNESW
        case 12: return .sizeAll
        case 13: return .upArrow
        case 14: return .hand
        case 15: return .pin
        case 16: return .person
        default: return nil
        }
    }

    /// 当 INF 缺少标准 Schemes 行时，从常见 `[Strings]` 键名进行保守映射
    public static func fromStringKey(_ rawKey: String) -> CursorRole? {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch key {
        case "pointer", "normal", "arrow", "normalselect":
            return .arrow
        case "help", "helpsel", "helpselect":
            return .help
        case "work", "working", "appstarting":
            return .appStarting
        case "busy", "wait":
            return .wait
        case "cross", "precision", "precisionselect":
            return .cross
        case "text", "ibeam", "beam", "textselect":
            return .ibeam
        case "hand", "handwriting", "pen":
            return .handwriting
        case "unavailiable", "unavailable", "no", "no_drop":
            return .no
        case "vert", "vertical", "sizens":
            return .sizeNS
        case "horz", "horizontal", "sizewe":
            return .sizeWE
        case "dgn1", "nwse", "sizenwse":
            return .sizeNWSE
        case "dgn2", "nesw", "sizenesw":
            return .sizeNESW
        case "move", "sizeall":
            return .sizeAll
        case "alternate", "alt", "uparrow":
            return .upArrow
        case "link", "linkselect", "pointinghand":
            return .hand
        case "pin", "loc", "location":
            return .pin
        case "person", "people":
            return .person
        default:
            return nil
        }
    }
}
