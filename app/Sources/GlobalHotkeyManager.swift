import Carbon.HIToolbox
import Foundation

/// 基于 macOS Carbon `RegisterEventHotKey` 的零 TCC 全局热键管理器。
/// 无需“辅助功能”或“输入监控”权限，支持全局紧急恢复系统光标（⌘⌥⇧R）与方案循环切换（⌘⌥⇧S）。
@MainActor
final class GlobalHotkeyManager {
    struct RegistrationResult: Equatable {
        let restoreRegistered: Bool
        let cycleRegistered: Bool

        var allRegistered: Bool { restoreRegistered && cycleRegistered }
        var anyRegistered: Bool { restoreRegistered || cycleRegistered }
    }

    private static let signature: OSType = 0x41555241 // "AURA"
    private static let emergencyRestoreID: UInt32 = 1
    private static let cycleSchemeID: UInt32 = 2

    private nonisolated(unsafe) var eventHandlerRef: EventHandlerRef?
    private nonisolated(unsafe) var restoreHotKeyRef: EventHotKeyRef?
    private nonisolated(unsafe) var cycleHotKeyRef: EventHotKeyRef?
    private var isRegistered = false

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
        if let restoreHotKeyRef {
            UnregisterEventHotKey(restoreHotKeyRef)
        }
        if let cycleHotKeyRef {
            UnregisterEventHotKey(cycleHotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    @discardableResult
    func setEnabled(_ enabled: Bool) -> RegistrationResult {
        if enabled {
            return registerIfNeeded()
        } else {
            unregister()
            return RegistrationResult(restoreRegistered: false, cycleRegistered: false)
        }
    }

    private func registerIfNeeded() -> RegistrationResult {
        if isRegistered {
            return RegistrationResult(
                restoreRegistered: restoreHotKeyRef != nil,
                cycleRegistered: cycleHotKeyRef != nil
            )
        }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.carbonCallback,
            1,
            &eventType,
            selfPointer,
            &eventHandlerRef
        )
        guard installStatus == noErr else {
            eventHandlerRef = nil
            return RegistrationResult(restoreRegistered: false, cycleRegistered: false)
        }

        let modifiers = UInt32(cmdKey | optionKey | shiftKey)

        let restoreID = EventHotKeyID(signature: Self.signature, id: Self.emergencyRestoreID)
        let restoreStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_R),
            modifiers,
            restoreID,
            GetApplicationEventTarget(),
            0,
            &restoreHotKeyRef
        )
        if restoreStatus != noErr {
            restoreHotKeyRef = nil
        }

        let cycleID = EventHotKeyID(signature: Self.signature, id: Self.cycleSchemeID)
        let cycleStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_S),
            modifiers,
            cycleID,
            GetApplicationEventTarget(),
            0,
            &cycleHotKeyRef
        )
        if cycleStatus != noErr {
            cycleHotKeyRef = nil
        }

        let result = RegistrationResult(
            restoreRegistered: restoreStatus == noErr && restoreHotKeyRef != nil,
            cycleRegistered: cycleStatus == noErr && cycleHotKeyRef != nil
        )
        if !result.anyRegistered {
            unregister()
        } else {
            isRegistered = true
        }
        return result
    }

    private func unregister() {
        if let restoreHotKeyRef {
            UnregisterEventHotKey(restoreHotKeyRef)
            self.restoreHotKeyRef = nil
        }
        if let cycleHotKeyRef {
            UnregisterEventHotKey(cycleHotKeyRef)
            self.cycleHotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        isRegistered = false
    }

    private func handleHotKeyID(_ id: UInt32) {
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
        DispatchQueue.main.async {
            manager.handleHotKeyID(id)
        }
        return noErr
    }
}
