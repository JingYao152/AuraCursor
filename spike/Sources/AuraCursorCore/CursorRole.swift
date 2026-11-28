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
        case .arrow: return "常规选择（箭头）"
        case .help: return "帮助选择"
        case .appStarting: return "后台运行"
        case .wait: return "等待"
        case .cross: return "精确选择"
        case .ibeam: return "文本选择"
        case .handwriting: return "手写"
        case .no: return "不可用"
        case .sizeNS: return "垂直调整"
        case .sizeWE: return "水平调整"
        case .sizeNWSE: return "对角线调整 1"
        case .sizeNESW: return "对角线调整 2"
        case .sizeAll: return "移动"
        case .upArrow: return "候选选择"
        case .hand: return "链接选择（手型）"
        case .pin: return "位置选择"
        case .person: return "人员选择"
        }
    }

    public var shortBadgeName: String {
        switch self {
        case .arrow: return "箭头"
        case .help: return "帮助"
        case .appStarting: return "后台"
        case .wait: return "等待"
        case .cross: return "十字"
        case .ibeam: return "文本"
        case .handwriting: return "手写"
        case .no: return "禁止"
        case .sizeNS: return "上下"
        case .sizeWE: return "左右"
        case .sizeNWSE: return "斜向1"
        case .sizeNESW: return "斜向2"
        case .sizeAll: return "移动"
        case .upArrow: return "向上"
        case .hand: return "手型"
        case .pin: return "位置"
        case .person: return "人员"
        }
    }

    /// 公开 Beta 核心可应用角色（箭头 / 文本 / 手型）
    public static let coreApplicableRoles: [CursorRole] = [.arrow, .ibeam, .hand]

    /// 是否为公开 Beta 支持系统级应用的核心角色（箭头 / 文本 / 手型）
    public var isCoreApplicable: Bool {
        switch self {
        case .arrow, .ibeam, .hand:
            return true
        default:
            return false
        }
    }

    /// 向后兼容别名：现覆盖箭头、文本与手型三个公开 Beta 核心角色
    public var isApplicableInMVP: Bool {
        isCoreApplicable
    }

    /// 底部操作栏“应用”按钮目标文案
    public var applyActionTitle: String {
        switch self {
        case .arrow: return "应用到系统箭头"
        case .ibeam: return "应用到系统文本光标"
        case .hand: return "应用到系统手型光标"
        default: return "暂不支持应用"
        }
    }

    /// 恢复单个角色时的按钮文案
    public var restoreActionTitle: String {
        switch self {
        case .arrow: return "恢复系统箭头"
        case .ibeam: return "恢复文本光标"
        case .hand: return "恢复手型光标"
        default: return "恢复系统光标"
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
