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
            return AuraL10n.controller("controller.login_item.status.enabled")
        case .notRegistered:
            return AuraL10n.controller("controller.login_item.status.not_registered")
        case .requiresApproval:
            return AuraL10n.controller("controller.login_item.status.requires_approval")
        case .unavailable:
            return AuraL10n.controller("controller.login_item.status.unavailable")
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
                ? AuraL10n.controller("controller.login_item.notice.disabled_externally")
                : nil
        case .requiresApproval:
            status = .requiresApproval
            externalNotice = AuraL10n.controller("controller.login_item.notice.requires_approval")
        case .notFound:
            status = .unavailable(AuraL10n.controller("controller.login_item.unavailable.not_found"))
            externalNotice = expectedEnabled
                ? AuraL10n.controller("controller.login_item.notice.move_to_applications")
                : nil
        @unknown default:
            status = .unavailable(AuraL10n.controller("controller.login_item.unavailable.unknown"))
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
            let message = enabled
                ? AuraL10n.controller("controller.login_item.error.enable_failed", error.localizedDescription)
                : AuraL10n.controller("controller.login_item.error.disable_failed", error.localizedDescription)
            throw LoginItemError.message(message)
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
