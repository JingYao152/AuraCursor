import Carbon.HIToolbox
import Foundation

/// 基于 macOS Carbon `RegisterEventHotKey` 的零 TCC 全局热键管理器。
/// 无需“辅助功能”或“输入监控”权限，支持自定义紧急恢复与方案循环切换快捷键、录制期暂停及按动作原子更新。
@MainActor
final class GlobalHotkeyManager {
    struct Bindings: Equatable, Sendable {
        var emergencyRestore: GlobalHotkeyShortcut
        var cycleScheme: GlobalHotkeyShortcut
        var schemeHotkeys: [UUID: GlobalHotkeyShortcut] = [:]

        static let `default` = Bindings(
            emergencyRestore: .defaultEmergencyRestore,
            cycleScheme: .defaultCycleScheme,
            schemeHotkeys: [:]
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

    struct RegistrationResult: Equatable, Sendable {
        let restoreRegistered: Bool
        let cycleRegistered: Bool
        let restoreStatus: OSStatus
        let cycleStatus: OSStatus
        let schemeRegistered: [UUID: Bool]

        init(
            restoreRegistered: Bool,
            cycleRegistered: Bool,
            restoreStatus: OSStatus,
            cycleStatus: OSStatus,
            schemeRegistered: [UUID: Bool] = [:]
        ) {
            self.restoreRegistered = restoreRegistered
            self.cycleRegistered = cycleRegistered
            self.restoreStatus = restoreStatus
            self.cycleStatus = cycleStatus
            self.schemeRegistered = schemeRegistered
        }

        static let inactive = RegistrationResult(
            restoreRegistered: false,
            cycleRegistered: false,
            restoreStatus: noErr,
            cycleStatus: noErr,
            schemeRegistered: [:]
        )

        var allRegistered: Bool { restoreRegistered && cycleRegistered }
        var anyRegistered: Bool { restoreRegistered || cycleRegistered || schemeRegistered.values.contains(true) }
        var allSchemesRegistered: Bool { schemeRegistered.values.allSatisfy { $0 } }

        func isRegistered(for action: GlobalHotkeyAction) -> Bool {
            switch action {
            case .emergencyRestore: return restoreRegistered
            case .cycleScheme: return cycleRegistered
            }
        }

        func isSchemeRegistered(_ id: UUID) -> Bool {
            schemeRegistered[id] ?? false
        }
    }

    enum ActionUpdateOutcome: Equatable, Sendable {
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
    private static let initialSchemeHotKeyID: UInt32 = 100

    private nonisolated(unsafe) var eventHandlerRef: EventHandlerRef?
    private nonisolated(unsafe) var restoreHotKeyRef: EventHotKeyRef?
    private nonisolated(unsafe) var cycleHotKeyRef: EventHotKeyRef?
    private nonisolated(unsafe) var schemeHotKeyRefs: [UUID: EventHotKeyRef] = [:]

    private var isEnabled = false
    private var isSuspended = false
    private var currentBindings: Bindings = .default
    private var lastRestoreStatus: OSStatus = noErr
    private var lastCycleStatus: OSStatus = noErr
    private var lastSchemeStatuses: [UUID: OSStatus] = [:]
    private var schemeUUIDToID: [UUID: UInt32] = [:]
    private var schemeIDToUUID: [UInt32: UUID] = [:]
    private var nextSchemeHotKeyID: UInt32 = initialSchemeHotKeyID

    private let onEmergencyRestore: () -> Void
    private let onCycleScheme: () -> Void
    private let onApplyScheme: (@MainActor (UUID) -> Void)?

    init(
        onEmergencyRestore: @escaping () -> Void,
        onCycleScheme: @escaping () -> Void,
        onApplyScheme: (@MainActor (UUID) -> Void)? = nil
    ) {
        self.onEmergencyRestore = onEmergencyRestore
        self.onCycleScheme = onCycleScheme
        self.onApplyScheme = onApplyScheme
    }

    deinit {
        nonisolated(unsafe) let restoreRef = restoreHotKeyRef
        nonisolated(unsafe) let cycleRef = cycleHotKeyRef
        nonisolated(unsafe) let schemeRefs = Array(schemeHotKeyRefs.values)
        nonisolated(unsafe) let handlerRef = eventHandlerRef
        let cleanup: @Sendable () -> Void = {
            if let restoreRef { UnregisterEventHotKey(restoreRef) }
            if let cycleRef { UnregisterEventHotKey(cycleRef) }
            for ref in schemeRefs { UnregisterEventHotKey(ref) }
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
        var schemeMap: [UUID: Bool] = [:]
        for schemeID in currentBindings.schemeHotkeys.keys {
            schemeMap[schemeID] = (schemeHotKeyRefs[schemeID] != nil)
        }
        return RegistrationResult(
            restoreRegistered: restoreHotKeyRef != nil,
            cycleRegistered: cycleHotKeyRef != nil,
            restoreStatus: lastRestoreStatus,
            cycleStatus: lastCycleStatus,
            schemeRegistered: schemeMap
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

    @discardableResult
    func updateSchemeBinding(_ newShortcut: GlobalHotkeyShortcut?, for schemeID: UUID) -> ActionUpdateOutcome {
        let oldShortcut = currentBindings.schemeHotkeys[schemeID]
        let alreadyEffective: Bool
        if let newShortcut {
            alreadyEffective = (oldShortcut == newShortcut) && (!shouldBeActive || currentResult.isSchemeRegistered(schemeID))
        } else {
            alreadyEffective = (oldShortcut == nil) && (!shouldBeActive || schemeHotKeyRefs[schemeID] == nil)
        }
        guard !alreadyEffective else {
            return .updated(currentResult)
        }

        currentBindings.schemeHotkeys[schemeID] = newShortcut
        guard shouldBeActive else {
            if newShortcut == nil {
                lastSchemeStatuses.removeValue(forKey: schemeID)
            }
            return .updated(currentResult)
        }

        unregisterScheme(schemeID)

        guard let newShortcut else {
            return .updated(currentResult)
        }

        guard ensureEventHandlerInstalled() else {
            let installErr = lastRestoreStatus != noErr ? lastRestoreStatus : OSStatus(eventInternalErr)
            currentBindings.schemeHotkeys[schemeID] = oldShortcut
            return .rollbackFailed(currentResult, failedStatus: installErr)
        }

        let newStatus = registerScheme(schemeID, shortcut: newShortcut)
        if newStatus == noErr, currentResult.isSchemeRegistered(schemeID) {
            return .updated(currentResult)
        }

        currentBindings.schemeHotkeys[schemeID] = oldShortcut
        guard let oldShortcut else {
            return .rolledBack(currentResult, failedStatus: newStatus)
        }
        let rollbackStatus = registerScheme(schemeID, shortcut: oldShortcut)
        if rollbackStatus == noErr, currentResult.isSchemeRegistered(schemeID) {
            return .rolledBack(currentResult, failedStatus: newStatus)
        }
        return .rollbackFailed(currentResult, failedStatus: newStatus)
    }

    private func syncRegistrations() -> RegistrationResult {
        unregisterAllHotKeys()
        guard shouldBeActive else {
            lastRestoreStatus = noErr
            lastCycleStatus = noErr
            lastSchemeStatuses.removeAll()
            return .inactive
        }
        guard ensureEventHandlerInstalled() else {
            return currentResult
        }
        _ = registerAction(.emergencyRestore, shortcut: currentBindings.emergencyRestore)
        _ = registerAction(.cycleScheme, shortcut: currentBindings.cycleScheme)
        for schemeID in currentBindings.schemeHotkeys.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
            if let shortcut = currentBindings.schemeHotkeys[schemeID] {
                _ = registerScheme(schemeID, shortcut: shortcut)
            }
        }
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

    @discardableResult
    private func registerScheme(_ schemeID: UUID, shortcut: GlobalHotkeyShortcut) -> OSStatus {
        let idValue: UInt32
        if let existing = schemeUUIDToID[schemeID] {
            idValue = existing
        } else {
            idValue = nextSchemeHotKeyID
            nextSchemeHotKeyID &+= 1
            schemeUUIDToID[schemeID] = idValue
            schemeIDToUUID[idValue] = schemeID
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
        schemeHotKeyRefs[schemeID] = (status == noErr) ? ref : nil
        lastSchemeStatuses[schemeID] = status
        return status
    }

    private func unregisterScheme(_ schemeID: UUID) {
        if let ref = schemeHotKeyRefs.removeValue(forKey: schemeID) {
            UnregisterEventHotKey(ref)
        }
        lastSchemeStatuses.removeValue(forKey: schemeID)
        if let idValue = schemeUUIDToID.removeValue(forKey: schemeID) {
            schemeIDToUUID.removeValue(forKey: idValue)
        }
    }

    private func unregisterAllHotKeys() {
        unregisterAction(.emergencyRestore)
        unregisterAction(.cycleScheme)
        for ref in schemeHotKeyRefs.values {
            UnregisterEventHotKey(ref)
        }
        schemeHotKeyRefs.removeAll()
        lastSchemeStatuses.removeAll()
        schemeUUIDToID.removeAll()
        schemeIDToUUID.removeAll()
        nextSchemeHotKeyID = Self.initialSchemeHotKeyID
    }

    private func handleHotKeyID(_ id: UInt32) {
        guard shouldBeActive else { return }
        switch id {
        case Self.emergencyRestoreID:
            onEmergencyRestore()
        case Self.cycleSchemeID:
            onCycleScheme()
        default:
            if let schemeID = schemeIDToUUID[id] {
                onApplyScheme?(schemeID)
            }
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
