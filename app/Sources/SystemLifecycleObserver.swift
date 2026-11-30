import AppKit
import Foundation

@MainActor
final class SystemLifecycleObserver {
    private var wakeObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?
    private var frontmostAppObserver: NSObjectProtocol?
    private var wakeWorkItem: DispatchWorkItem?
    private var screenWorkItem: DispatchWorkItem?
    private var frontmostWorkItem: DispatchWorkItem?

    private let onWake: () -> Void
    private let onScreenParametersChanged: () -> Void
    private let onAppDidBecomeActive: () -> Void
    private let onFrontmostAppChanged: (String?, String?) -> Void

    init(
        onWake: @escaping () -> Void,
        onScreenParametersChanged: @escaping () -> Void,
        onAppDidBecomeActive: @escaping () -> Void,
        onFrontmostAppChanged: @escaping (String?, String?) -> Void = { _, _ in }
    ) {
        self.onWake = onWake
        self.onScreenParametersChanged = onScreenParametersChanged
        self.onAppDidBecomeActive = onAppDidBecomeActive
        self.onFrontmostAppChanged = onFrontmostAppChanged

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleWakeCheck()
            }
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleScreenCheck()
            }
        }

        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onAppDidBecomeActive()
            }
        }

        frontmostAppObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier
            let appName = app?.localizedName
            Task { @MainActor [weak self] in
                self?.scheduleFrontmostAppChange(bundleID: bundleID, appName: appName)
            }
        }
    }

    deinit {
        wakeWorkItem?.cancel()
        screenWorkItem?.cancel()
        frontmostWorkItem?.cancel()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
        if let frontmostAppObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(frontmostAppObserver)
        }
    }

    private func scheduleFrontmostAppChange(bundleID: String?, appName: String?) {
        frontmostWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.onFrontmostAppChanged(bundleID, appName)
        }
        frontmostWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }

    private func scheduleWakeCheck() {
        wakeWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.onWake()
        }
        wakeWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: workItem)
    }

    private func scheduleScreenCheck() {
        screenWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.onScreenParametersChanged()
        }
        screenWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: workItem)
    }
}
