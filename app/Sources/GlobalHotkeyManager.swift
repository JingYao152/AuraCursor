import Carbon.HIToolbox
import Foundation

/// 基于 macOS Carbon `RegisterEventHotKey` 的零 TCC 全局热键管理器。
/// 无需“辅助功能”或“输入监控”权限，支持自定义紧急恢复与方案循环切换快捷键、录制期暂停及按动作原子更新。
@MainActor
final class GlobalHotkeyManager {
    struct Bindings: Equatable {
        var emergencyRestore: GlobalHotkeyShortcut
        var cycleScheme: GlobalHotkeyShortcut

        static let `default` = Bindings(
            emergencyRestore: .defaultEmergencyRestore,
            cycleScheme: .defaultCycleScheme
        )

        subscript(_ action: GlobalHotkeyAction) -> GlobalHotkeyShortcut {
            get {
                switch action {
                case .emergencyRestore: return emergencyRestore
                case .cycleScheme: return cycleScheme
                }
            }
            set {
                switch action {
                case .emergencyRestore: emergencyRestore = newValue
                case .cycleScheme: cycleScheme = newValue
                }
            }
        }
    }

    struct RegistrationResult: Equatable {
        let restoreRegistered: Bool
        let cycleRegistered: Bool
        let restoreStatus: OSStatus
        let cycleStatus: OSStatus

        static let inactive = RegistrationResult(
            restoreRegistered: false,
            cycleRegistered: false,
            restoreStatus: noErr,
            cycleStatus: noErr
        )

        var allRegistered: Bool { restoreRegistered && cycleRegistered }
        var anyRegistered: Bool { restoreRegistered || cycleRegistered }

        func isRegistered(for action: GlobalHotkeyAction) -> Bool {
            switch action {
            case .emergencyRestore: return restoreRegistered
            case .cycleScheme: return cycleRegistered
            }
        }
    }

    enum ActionUpdateOutcome: Equatable {
        case updated(RegistrationResult)
        case rolledBack(RegistrationResult, failedStatus: OSStatus)
        case rollbackFailed(RegistrationResult, failedStatus: OSStatus)

        var registrationResult: RegistrationResult {
            switch self {
            case .updated(let result),
                 .rolledBack(let result, _),
                 .rollbackFailed(let result, _):
                return result
            }
        }
    }

    private static let signature: OSType = 0x41555241 // "AURA"
    private static let emergencyRestoreID: UInt32 = 1
    private static let cycleSchemeID: UInt32 = 2

    private nonisolated(unsafe) var eventHandlerRef: EventHandlerRef?
    private nonisolated(unsafe) var restoreHotKeyRef: EventHotKeyRef?
    private nonisolated(unsafe) var cycleHotKeyRef: EventHotKeyRef?

    private var isEnabled = false
    private var isSuspended = false
    private var currentBindings: Bindings = .default
    private var lastRestoreStatus: OSStatus = noErr
    private var lastCycleStatus: OSStatus = noErr

    private let onEmergencyRestore: () -> Void
    private let onCycleScheme: () -> Void

    init(
        onEmergencyRestore: @escaping () -> Void,
        onCycleScheme: @escaping () -> Void
    ) {
        self.onEmergencyRestore = onEmergencyRestore
        self.onCycleScheme = onCycleScheme
    }

    deinit {
        nonisolated(unsafe) let restoreRef = restoreHotKeyRef
        nonisolated(unsafe) let cycleRef = cycleHotKeyRef
        nonisolated(unsafe) let handlerRef = eventHandlerRef
        let cleanup: @Sendable () -> Void = {
            if let restoreRef { UnregisterEventHotKey(restoreRef) }
            if let cycleRef { UnregisterEventHotKey(cycleRef) }
            if let handlerRef { RemoveEventHandler(handlerRef) }
        }
        if Thread.isMainThread {
            cleanup()
        } else {
            DispatchQueue.main.async(execute: cleanup)
        }
    }

    private var shouldBeActive: Bool {
        isEnabled && !isSuspended
    }

    var currentResult: RegistrationResult {
        RegistrationResult(
            restoreRegistered: restoreHotKeyRef != nil,
            cycleRegistered: cycleHotKeyRef != nil,
            restoreStatus: lastRestoreStatus,
            cycleStatus: lastCycleStatus
        )
    }

    @discardableResult
    func setEnabled(_ enabled: Bool) -> RegistrationResult {
        apply(enabled: enabled, bindings: currentBindings, clearSuspension: true)
    }

    @discardableResult
    func apply(enabled: Bool, bindings: Bindings, clearSuspension: Bool = false) -> RegistrationResult {
        isEnabled = enabled
        currentBindings = bindings
        if clearSuspension {
            isSuspended = false
        }
        return syncRegistrations()
    }

    @discardableResult
    func setSuspended(_ suspended: Bool) -> RegistrationResult {
        guard isSuspended != suspended else { return currentResult }
        isSuspended = suspended
        return syncRegistrations()
    }

    /// 仅注销并重注册发生变更的单条动作，不动摇另一条已生效的热键；若新快捷键冲突则自动回滚旧快捷键。
    /// 若相同快捷键上次注册失败，允许重新录入同一组合以重试注册。
    @discardableResult
    func updateBinding(_ newShortcut: GlobalHotkeyShortcut, for action: GlobalHotkeyAction) -> ActionUpdateOutcome {
        let oldShortcut = currentBindings[action]
        let alreadyEffective = (oldShortcut == newShortcut) && (!shouldBeActive || currentResult.isRegistered(for: action))
        guard !alreadyEffective else {
            return .updated(currentResult)
        }

        currentBindings[action] = newShortcut
        guard shouldBeActive else {
            return .updated(currentResult)
        }

        guard ensureEventHandlerInstalled() else {
            let installErr = (action == .emergencyRestore) ? lastRestoreStatus : lastCycleStatus
            currentBindings[action] = oldShortcut
            return .rollbackFailed(currentResult, failedStatus: installErr)
        }

        unregisterAction(action)
        let newStatus = registerAction(action, shortcut: newShortcut)
        if newStatus == noErr, currentResult.isRegistered(for: action) {
            return .updated(currentResult)
        }

        // 新快捷键注册失败，回滚到旧快捷键
        currentBindings[action] = oldShortcut
        let rollbackStatus = registerAction(action, shortcut: oldShortcut)
        if rollbackStatus == noErr, currentResult.isRegistered(for: action) {
            return .rolledBack(currentResult, failedStatus: newStatus)
        }
        return .rollbackFailed(currentResult, failedStatus: newStatus)
    }

    private func syncRegistrations() -> RegistrationResult {
        unregisterAllHotKeys()
        guard shouldBeActive else {
            lastRestoreStatus = noErr
            lastCycleStatus = noErr
            return .inactive
        }
        guard ensureEventHandlerInstalled() else {
            return currentResult
        }
        _ = registerAction(.emergencyRestore, shortcut: currentBindings.emergencyRestore)
        _ = registerAction(.cycleScheme, shortcut: currentBindings.cycleScheme)
        return currentResult
    }

    private func ensureEventHandlerInstalled() -> Bool {
        if eventHandlerRef != nil {
            return true
        }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.carbonCallback,
            1,
            &eventType,
            selfPointer,
            &eventHandlerRef
        )
        if status != noErr {
            eventHandlerRef = nil
            lastRestoreStatus = status
            lastCycleStatus = status
            return false
        }
        return true
    }

    @discardableResult
    private func registerAction(_ action: GlobalHotkeyAction, shortcut: GlobalHotkeyShortcut) -> OSStatus {
        let idValue: UInt32
        switch action {
        case .emergencyRestore: idValue = Self.emergencyRestoreID
        case .cycleScheme: idValue = Self.cycleSchemeID
        }
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: idValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        switch action {
        case .emergencyRestore:
            restoreHotKeyRef = (status == noErr) ? ref : nil
            lastRestoreStatus = status
        case .cycleScheme:
            cycleHotKeyRef = (status == noErr) ? ref : nil
            lastCycleStatus = status
        }
        return status
    }

    private func unregisterAction(_ action: GlobalHotkeyAction) {
        switch action {
        case .emergencyRestore:
            if let restoreHotKeyRef {
                UnregisterEventHotKey(restoreHotKeyRef)
                self.restoreHotKeyRef = nil
            }
            lastRestoreStatus = noErr
        case .cycleScheme:
            if let cycleHotKeyRef {
                UnregisterEventHotKey(cycleHotKeyRef)
                self.cycleHotKeyRef = nil
            }
            lastCycleStatus = noErr
        }
    }

    private func unregisterAllHotKeys() {
        unregisterAction(.emergencyRestore)
        unregisterAction(.cycleScheme)
    }

    private func handleHotKeyID(_ id: UInt32) {
        guard shouldBeActive else { return }
        switch id {
        case Self.emergencyRestoreID:
            onEmergencyRestore()
        case Self.cycleSchemeID:
            onCycleScheme()
        default:
            break
        }
    }

    private static let carbonCallback: EventHandlerUPP = { _, eventRef, userData in
        guard let eventRef, let userData else { return noErr }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            eventRef,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr, hotKeyID.signature == GlobalHotkeyManager.signature else {
            return noErr
        }
        let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
        let id = hotKeyID.id
        Task { @MainActor [weak manager] in
            manager?.handleHotKeyID(id)
        }
        return noErr
    }
}
