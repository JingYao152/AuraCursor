import Foundation
import ServiceManagement

enum LoginItemStatus: Equatable {
    case enabled
    case notRegistered
    case requiresApproval
    case unavailable(String)

    var isEnabled: Bool {
        if case .enabled = self { return true }
        return false
    }

    var shortLabel: String {
        switch self {
        case .enabled:
            return "已开启"
        case .notRegistered:
            return "未开启"
        case .requiresApproval:
            return "需在系统设置允许"
        case .unavailable:
            return "当前构建不可用"
        }
    }
}

@MainActor
final class LoginItemManager: ObservableObject {
    @Published private(set) var status: LoginItemStatus = .notRegistered
    @Published private(set) var externalNotice: String?

    func refreshStatus(expectedEnabled: Bool) {
        let rawStatus = SMAppService.mainApp.status
        switch rawStatus {
        case .enabled:
            status = .enabled
            externalNotice = nil
        case .notRegistered:
            status = .notRegistered
            externalNotice = expectedEnabled
                ? "登录自启已在系统设置中被关闭，如需开机自动恢复光标可重新开启。"
                : nil
        case .requiresApproval:
            status = .requiresApproval
            externalNotice = "登录自启需要在“系统设置 → 通用 → 登录项与扩展”中手动允许 AuraCursor。"
        case .notFound:
            status = .unavailable("未找到可注册的登录项（开发/未签名路径可能受限）")
            externalNotice = expectedEnabled
                ? "当前应用路径暂不支持注册登录项，请将应用移至“应用程序”目录后重试。"
                : nil
        @unknown default:
            status = .unavailable("系统返回未知登录项状态")
            externalNotice = nil
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshStatus(expectedEnabled: enabled)
        } catch {
            refreshStatus(expectedEnabled: enabled)
            if case .requiresApproval = status {
                return
            }
            let action = enabled ? "开启" : "关闭"
            throw LoginItemError.message("无法\(action)登录自启：\(error.localizedDescription)")
        }
    }

    func unregisterIfNeeded() {
        let rawStatus = SMAppService.mainApp.status
        if rawStatus == .enabled || rawStatus == .requiresApproval {
            try? SMAppService.mainApp.unregister()
        }
        status = .notRegistered
        externalNotice = nil
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func dismissNotice() {
        externalNotice = nil
    }
}

private enum LoginItemError: Error, LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}
