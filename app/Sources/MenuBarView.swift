import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject private var controller = CursorController.shared
    @ObservedObject private var loginItemManager = CursorController.shared.loginItemManager
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if !controller.healthState.canApply {
                Text("引擎受限：系统光标保持默认")
            } else if let name = controller.appliedDisplayName {
                Text("已应用：\(name)")
            } else {
                Text("系统箭头：默认")
            }

            if controller.crashRecoveryNotice != nil {
                Text("上次异常退出，已恢复系统光标")
            }

            Divider()

            Button("恢复系统光标") {
                controller.restore()
            }
            .disabled(controller.appliedItemID == nil)

            Button("打开 AuraCursor 主窗口") {
                openMainWindow()
            }

            Divider()

            Toggle(
                "登录时自动启动（\(loginItemManager.status.shortLabel)）",
                isOn: Binding(
                    get: { loginItemManager.status.isEnabled },
                    set: { controller.setLaunchAtLogin($0) }
                )
            )

            if case .requiresApproval = loginItemManager.status {
                Button("在系统设置中允许登录项…") {
                    loginItemManager.openSystemSettings()
                }
            }

            Button("恢复并移除…") {
                openMainWindow()
                controller.requestResetConfirmation()
            }

            Divider()

            Button("退出 AuraCursor") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }

    private func openMainWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
