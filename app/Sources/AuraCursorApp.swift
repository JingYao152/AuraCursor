import AppKit
import SwiftUI

@main
struct AuraCursorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var controller = CursorController.shared

    var body: some Scene {
        Window("AuraCursor", id: "main") {
            ContentView()
                .environment(\.locale, controller.effectiveLocale)
        }
        .defaultSize(width: 980, height: 660)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(AuraL10n.shell("shell.menu.check_updates", controller.currentReleaseTag)) {
                    controller.openGitHubReleasesPage()
                }
            }
        }

        MenuBarExtra {
            MenuBarView()
                .environment(\.locale, controller.effectiveLocale)
        } label: {
            Image(systemName: menuBarSymbolName)
                .accessibilityLabel(AuraL10n.shell("shell.menubar.accessibility_label"))
        }
        .menuBarExtraStyle(.menu)
    }

    private var menuBarSymbolName: String {
        if !controller.healthState.canApply {
            return "exclamationmark.triangle"
        }
        return controller.appliedItemID != nil ? "cursorarrow.rays" : "cursorarrow"
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            sender.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        }
        sender.activate(ignoringOtherApps: true)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        CursorController.shared.restoreForTermination()
    }
}
