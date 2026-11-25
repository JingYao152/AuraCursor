import AppKit
import Foundation

@MainActor
final class SystemLifecycleObserver {
    private var wakeObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?
    private var wakeWorkItem: DispatchWorkItem?
    private var screenWorkItem: DispatchWorkItem?

    private let onWake: () -> Void
    private let onScreenParametersChanged: () -> Void
    private let onAppDidBecomeActive: () -> Void

    init(
        onWake: @escaping () -> Void,
        onScreenParametersChanged: @escaping () -> Void,
        onAppDidBecomeActive: @escaping () -> Void
    ) {
        self.onWake = onWake
        self.onScreenParametersChanged = onScreenParametersChanged
        self.onAppDidBecomeActive = onAppDidBecomeActive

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
    }

    deinit {
        wakeWorkItem?.cancel()
        screenWorkItem?.cancel()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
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
