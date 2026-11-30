import AppKit
import Foundation

@MainActor
final class SystemLifecycleObserver {
    private var wakeObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?
    private var frontmostAppObserver: NSObjectProtocol?
    private var launchObserver: NSObjectProtocol?
    private var appearanceObservation: NSKeyValueObservation?
    private var wakeWorkItem: DispatchWorkItem?
    private var screenWorkItem: DispatchWorkItem?
    private var frontmostWorkItem: DispatchWorkItem?
    private var appearanceWorkItem: DispatchWorkItem?
    private var committedIsDark: Bool?

    private let onWake: () -> Void
    private let onScreenParametersChanged: () -> Void
    private let onAppDidBecomeActive: () -> Void
    private let onFrontmostAppChanged: (String?, String?) -> Void
    private let onAppearanceChanged: (Bool) -> Void

    init(
        onWake: @escaping () -> Void,
        onScreenParametersChanged: @escaping () -> Void,
        onAppDidBecomeActive: @escaping () -> Void,
        onFrontmostAppChanged: @escaping (String?, String?) -> Void = { _, _ in },
        onAppearanceChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self.onWake = onWake
        self.onScreenParametersChanged = onScreenParametersChanged
        self.onAppDidBecomeActive = onAppDidBecomeActive
        self.onFrontmostAppChanged = onFrontmostAppChanged
        self.onAppearanceChanged = onAppearanceChanged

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

        // 延至 NSApp 就绪后注册 effectiveAppearance KVO；若此时 NSApp 仍为 nil，则在 didFinishLaunching 时兜底补注册
        launchObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.installAppearanceObserverIfReady()
            }
        }
        DispatchQueue.main.async { [weak self] in
            self?.installAppearanceObserverIfReady()
        }
    }

    deinit {
        wakeWorkItem?.cancel()
        screenWorkItem?.cancel()
        frontmostWorkItem?.cancel()
        appearanceWorkItem?.cancel()
        appearanceObservation?.invalidate()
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
        if let launchObserver {
            NotificationCenter.default.removeObserver(launchObserver)
        }
    }

    private func installAppearanceObserverIfReady() {
        guard appearanceObservation == nil, let app = NSApp else { return }
        committedIsDark = Self.isDarkAppearance(app.effectiveAppearance)
        appearanceObservation = app.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            // 始终通过主队列 FIFO 顺序读取最新 effectiveAppearance，避免无序 Task 竞态与非主线程读取
            DispatchQueue.main.async { [weak self] in
                self?.scheduleAppearanceChange()
            }
        }
    }

    private func scheduleAppearanceChange() {
        appearanceWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, let app = NSApp else { return }
            let latestIsDark = Self.isDarkAppearance(app.effectiveAppearance)
            guard self.committedIsDark != latestIsDark else { return }
            self.committedIsDark = latestIsDark
            self.onAppearanceChanged(latestIsDark)
        }
        appearanceWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: workItem)
    }

    nonisolated static func isDarkAppearance(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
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
