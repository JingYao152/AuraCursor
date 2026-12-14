import AppKit
import Foundation

extension CursorController {
    func setAutoApplyOnDrop(_ enabled: Bool) {
        preferences.autoApplyOnDrop = enabled
        preferencesStore.save(preferences)
    }

    func setLibraryViewMode(_ mode: LibraryViewMode) {
        preferences.libraryViewMode = mode
        preferencesStore.save(preferences)
    }

    func setLibraryFilter(_ filter: LibraryFilterMode) {
        preferences.libraryFilter = filter
        preferencesStore.save(preferences)
    }

    var currentHotkeyBindings: GlobalHotkeyManager.Bindings {
        var schemeHotkeys: [UUID: GlobalHotkeyShortcut] = [:]
        for scheme in savedSchemes {
            if let shortcut = scheme.hotkey {
                schemeHotkeys[scheme.id] = shortcut
            }
        }
        return GlobalHotkeyManager.Bindings(
            emergencyRestore: preferences.emergencyRestoreHotkey,
            cycleScheme: preferences.cycleSchemeHotkey,
            schemeHotkeys: schemeHotkeys
        )
    }

    var globalHotkeysSummaryLabel: String {
        "\(preferences.emergencyRestoreHotkey.displayString) / \(preferences.cycleSchemeHotkey.displayString)"
    }

    func hotkeyShortcut(for action: GlobalHotkeyAction) -> GlobalHotkeyShortcut {
        switch action {
        case .emergencyRestore: return preferences.emergencyRestoreHotkey
        case .cycleScheme: return preferences.cycleSchemeHotkey
        }
    }

    func setGlobalHotkeysSuspended(_ suspended: Bool) {
        let result = hotkeyManager?.setSuspended(suspended) ?? .inactive
        if !suspended {
            hotkeyRegistrationResult = result
        }
    }

    func setGlobalHotkeysEnabled(_ enabled: Bool) {
        guard preferences.globalHotkeysEnabled != enabled else { return }
        let restoreLabel = preferences.emergencyRestoreHotkey.displayString
        let cycleLabel = preferences.cycleSchemeHotkey.displayString

        if !enabled {
            preferences.globalHotkeysEnabled = false
            preferencesStore.save(preferences)
            hotkeyRegistrationResult = hotkeyManager?.apply(
                enabled: false,
                bindings: currentHotkeyBindings,
                clearSuspension: true
            ) ?? .inactive
            lifecycleNotice = AuraL10n.controller("controller.hotkeys.disabled")
            return
        }

        let result = hotkeyManager?.apply(
            enabled: true,
            bindings: currentHotkeyBindings,
            clearSuspension: true
        ) ?? .inactive
        hotkeyRegistrationResult = result
        if result.allRegistered {
            preferences.globalHotkeysEnabled = true
            preferencesStore.save(preferences)
            lifecycleNotice = AuraL10n.controller("controller.hotkeys.enabled_all", restoreLabel, cycleLabel)
        } else if result.anyRegistered {
            preferences.globalHotkeysEnabled = true
            preferencesStore.save(preferences)
            let activeLabel = result.restoreRegistered
                ? AuraL10n.controller("controller.hotkeys.action_restore_pair", restoreLabel)
                : AuraL10n.controller("controller.hotkeys.action_cycle_pair", cycleLabel)
            let conflictLabel = result.restoreRegistered ? cycleLabel : restoreLabel
            lifecycleNotice = AuraL10n.controller("controller.hotkeys.enabled_partial", activeLabel, conflictLabel)
        } else {
            preferences.globalHotkeysEnabled = false
            preferencesStore.save(preferences)
            errorMessage = AuraL10n.controller("controller.hotkeys.enable_failed_all", restoreLabel, cycleLabel)
        }
    }

    @discardableResult
    func updateGlobalHotkey(_ newShortcut: GlobalHotkeyShortcut, for action: GlobalHotkeyAction) -> String? {
        let otherAction: GlobalHotkeyAction = (action == .emergencyRestore) ? .cycleScheme : .emergencyRestore
        let otherShortcut = hotkeyShortcut(for: otherAction)
        if let conflictingScheme = savedSchemes.first(where: { $0.hotkey == newShortcut }) {
            return AuraL10n.controller("controller.hotkeys.conflict_with_scheme", conflictingScheme.name)
        }
        if case .failure(let validationError) = newShortcut.validate(against: otherShortcut) {
            return validationError.localizedDescription
        }

        let oldShortcut = hotkeyShortcut(for: action)
        let alreadyEffective = (oldShortcut == newShortcut)
            && (!preferences.globalHotkeysEnabled || hotkeyRegistrationResult.isRegistered(for: action))
        guard !alreadyEffective else { return nil }

        guard preferences.globalHotkeysEnabled else {
            setStoredHotkey(newShortcut, for: action)
            preferencesStore.save(preferences)
            _ = hotkeyManager?.apply(enabled: false, bindings: currentHotkeyBindings)
            lifecycleNotice = AuraL10n.controller(
                "controller.hotkeys.saved_pending_enable",
                action.displayName,
                newShortcut.displayString
            )
            return nil
        }

        guard let manager = hotkeyManager else {
            return AuraL10n.controller("controller.hotkeys.manager_not_ready")
        }

        let outcome = manager.updateBinding(newShortcut, for: action)
        hotkeyRegistrationResult = outcome.registrationResult

        switch outcome {
        case .updated:
            setStoredHotkey(newShortcut, for: action)
            preferencesStore.save(preferences)
            lifecycleNotice = AuraL10n.controller(
                "controller.hotkeys.updated",
                action.displayName,
                newShortcut.displayString
            )
            return nil
        case .rolledBack:
            let message = AuraL10n.controller(
                "controller.hotkeys.rolled_back",
                newShortcut.displayString,
                oldShortcut.displayString
            )
            errorMessage = message
            return message
        case .rollbackFailed:
            let message = AuraL10n.controller(
                "controller.hotkeys.rollback_failed",
                newShortcut.displayString,
                oldShortcut.displayString
            )
            errorMessage = message
            return message
        }
    }

    @discardableResult
    func updateSchemeHotkey(_ newShortcut: GlobalHotkeyShortcut?, for schemeID: UUID) -> String? {
        guard let index = savedSchemes.firstIndex(where: { $0.id == schemeID }) else {
            return AuraL10n.controller("controller.hotkeys.scheme_not_found")
        }
        let schemeName = savedSchemes[index].name
        let oldShortcut = savedSchemes[index].hotkey

        if let newShortcut {
            if newShortcut == preferences.emergencyRestoreHotkey || newShortcut == preferences.cycleSchemeHotkey {
                return GlobalHotkeyValidationError.duplicateBinding.localizedDescription
            }
            if let conflictingScheme = savedSchemes.first(where: { $0.id != schemeID && $0.hotkey == newShortcut }) {
                return AuraL10n.controller("controller.hotkeys.conflict_with_scheme", conflictingScheme.name)
            }
            let conflicts = [preferences.emergencyRestoreHotkey, preferences.cycleSchemeHotkey]
                + savedSchemes.filter { $0.id != schemeID }.compactMap(\.hotkey)
            if case .failure(let validationError) = newShortcut.validate(against: conflicts) {
                return validationError.localizedDescription
            }
        }

        let alreadyEffective = (oldShortcut == newShortcut)
            && (newShortcut == nil || !preferences.globalHotkeysEnabled || hotkeyRegistrationResult.isSchemeRegistered(schemeID))
        guard !alreadyEffective else { return nil }

        guard preferences.globalHotkeysEnabled else {
            savedSchemes[index].hotkey = newShortcut
            savedSchemes[index].updatedAt = Date()
            savedSchemeStore.save(savedSchemes)
            _ = hotkeyManager?.apply(enabled: false, bindings: currentHotkeyBindings)
            if let newShortcut {
                lifecycleNotice = AuraL10n.controller(
                    "controller.hotkeys.scheme_saved_pending_enable",
                    schemeName,
                    newShortcut.displayString
                )
            } else {
                lifecycleNotice = AuraL10n.controller("controller.hotkeys.scheme_cleared", schemeName)
            }
            return nil
        }

        guard let manager = hotkeyManager else {
            return AuraL10n.controller("controller.hotkeys.manager_not_ready")
        }

        let outcome = manager.updateSchemeBinding(newShortcut, for: schemeID)
        hotkeyRegistrationResult = outcome.registrationResult

        switch outcome {
        case .updated:
            savedSchemes[index].hotkey = newShortcut
            savedSchemes[index].updatedAt = Date()
            savedSchemeStore.save(savedSchemes)
            if let newShortcut {
                lifecycleNotice = AuraL10n.controller(
                    "controller.hotkeys.scheme_updated",
                    schemeName,
                    newShortcut.displayString
                )
            } else {
                lifecycleNotice = AuraL10n.controller("controller.hotkeys.scheme_cleared", schemeName)
            }
            return nil
        case .rolledBack:
            let newLabel = newShortcut?.displayString ?? ""
            let message: String
            if let oldShortcut {
                message = AuraL10n.controller(
                    "controller.hotkeys.scheme_rolled_back_prev",
                    newLabel,
                    oldShortcut.displayString
                )
            } else {
                message = AuraL10n.controller("controller.hotkeys.scheme_rolled_back_unbound", newLabel)
            }
            errorMessage = message
            return message
        case .rollbackFailed:
            let newLabel = newShortcut?.displayString ?? ""
            let oldLabel = oldShortcut?.displayString
                ?? AuraL10n.controller("controller.hotkeys.previous_binding_fallback")
            let message = AuraL10n.controller(
                "controller.hotkeys.scheme_rollback_failed",
                newLabel,
                oldLabel
            )
            errorMessage = message
            return message
        }
    }

    func clearAllSchemeHotkeys() {
        var changed = false
        for idx in savedSchemes.indices where savedSchemes[idx].hotkey != nil {
            savedSchemes[idx].hotkey = nil
            savedSchemes[idx].updatedAt = Date()
            changed = true
        }
        guard changed else { return }
        savedSchemeStore.save(savedSchemes)
        hotkeyRegistrationResult = hotkeyManager?.apply(
            enabled: preferences.globalHotkeysEnabled,
            bindings: currentHotkeyBindings,
            clearSuspension: true
        ) ?? .inactive
        lifecycleNotice = AuraL10n.controller("controller.hotkeys.cleared_all_schemes")
    }

    @discardableResult
    func resetGlobalHotkey(for action: GlobalHotkeyAction) -> String? {
        updateGlobalHotkey(action.defaultShortcut, for: action)
    }

    @discardableResult
    func resetAllGlobalHotkeys() -> String? {
        let defaultRestore = GlobalHotkeyShortcut.defaultEmergencyRestore
        let defaultCycle = GlobalHotkeyShortcut.defaultCycleScheme
        let defaultReserved = [defaultRestore, defaultCycle]

        var clearedSchemeNames: [String] = []
        for idx in savedSchemes.indices {
            if let hk = savedSchemes[idx].hotkey, defaultReserved.contains(hk) {
                clearedSchemeNames.append(savedSchemes[idx].name)
                savedSchemes[idx].hotkey = nil
                savedSchemes[idx].updatedAt = Date()
            }
        }
        if !clearedSchemeNames.isEmpty {
            savedSchemeStore.save(savedSchemes)
        }

        let targetBindings = GlobalHotkeyManager.Bindings(
            emergencyRestore: defaultRestore,
            cycleScheme: defaultCycle,
            schemeHotkeys: Dictionary(
                uniqueKeysWithValues: savedSchemes.compactMap { scheme in
                    scheme.hotkey.map { (scheme.id, $0) }
                }
            )
        )

        let oldBindings = currentHotkeyBindings
        let alreadyEffective = (oldBindings == targetBindings)
            && clearedSchemeNames.isEmpty
            && (!preferences.globalHotkeysEnabled || hotkeyRegistrationResult.allRegistered)
        guard !alreadyEffective else { return nil }

        let clearedSuffix = clearedSchemeNames.isEmpty
            ? ""
            : AuraL10n.controller(
                "controller.hotkeys.reset_cleared_suffix",
                clearedSchemeNames.joined(separator: AuraL10n.controller("controller.separator.list"))
            )

        if !preferences.globalHotkeysEnabled {
            preferences.emergencyRestoreHotkey = defaultRestore
            preferences.cycleSchemeHotkey = defaultCycle
            preferencesStore.save(preferences)
            hotkeyRegistrationResult = hotkeyManager?.apply(
                enabled: false,
                bindings: targetBindings,
                clearSuspension: true
            ) ?? .inactive
            lifecycleNotice = AuraL10n.controller(
                "controller.hotkeys.reset_all_done",
                defaultRestore.displayString,
                defaultCycle.displayString,
                clearedSuffix
            )
            return nil
        }

        let result = hotkeyManager?.apply(
            enabled: true,
            bindings: targetBindings,
            clearSuspension: true
        ) ?? .inactive
        hotkeyRegistrationResult = result
        preferences.emergencyRestoreHotkey = defaultRestore
        preferences.cycleSchemeHotkey = defaultCycle
        preferencesStore.save(preferences)

        if result.allRegistered {
            lifecycleNotice = AuraL10n.controller(
                "controller.hotkeys.reset_all_done",
                defaultRestore.displayString,
                defaultCycle.displayString,
                clearedSuffix
            )
            return nil
        } else if result.anyRegistered {
            let conflictLabel = result.restoreRegistered
                ? defaultCycle.displayString
                : defaultRestore.displayString
            let msg = AuraL10n.controller("controller.hotkeys.reset_all_partial", conflictLabel, clearedSuffix)
            lifecycleNotice = msg
            return msg
        } else {
            let msg = AuraL10n.controller(
                "controller.hotkeys.reset_all_conflict_both",
                defaultRestore.displayString,
                defaultCycle.displayString,
                clearedSuffix
            )
            errorMessage = msg
            return msg
        }
    }

    private func setStoredHotkey(_ shortcut: GlobalHotkeyShortcut, for action: GlobalHotkeyAction) {
        switch action {
        case .emergencyRestore:
            preferences.emergencyRestoreHotkey = shortcut
        case .cycleScheme:
            preferences.cycleSchemeHotkey = shortcut
        }
    }

    var activeSavedScheme: SavedCursorScheme? {
        guard !appliedEntryIDsByRole.isEmpty else { return nil }
        if let activeID = activeSavedSchemeID,
           let matched = savedSchemes.first(where: { $0.id == activeID }),
           matched.resolvedMap() == appliedEntryIDsByRole {
            return matched
        }
        return savedSchemes.first { scheme in
            let map = scheme.resolvedMap()
            return !map.isEmpty && map == appliedEntryIDsByRole
        }
    }

    var previousSavedScheme: SavedCursorScheme? {
        guard let prevID = previousSavedSchemeID,
              prevID != activeSavedScheme?.id else { return nil }
        return savedSchemes.first(where: { $0.id == prevID })
    }

    func applySavedScheme(id: UUID) {
        guard let scheme = savedSchemes.first(where: { $0.id == id }) else { return }
        applySavedScheme(scheme)
    }

    func switchToPreviousSavedScheme() {
        guard let prev = previousSavedScheme else { return }
        applySavedScheme(prev)
    }

    func cycleToNextSavedScheme() {
        guard !savedSchemes.isEmpty else {
            lifecycleNotice = AuraL10n.controller("controller.scheme.none_to_cycle")
            return
        }
        let currentID = activeSavedScheme?.id
        let currentIndex = currentID.flatMap { id in savedSchemes.firstIndex(where: { $0.id == id }) }
        let nextIndex = currentIndex.map { ($0 + 1) % savedSchemes.count } ?? 0
        applySavedScheme(savedSchemes[nextIndex])
    }

    func rebindEntryRole(entryID: UUID, to newRole: CursorRole?) {
        guard let existing = library.entry(id: entryID), existing.role != newRole else { return }
        let oldAppliedRoles = appliedEntryIDsByRole.filter { $0.value == entryID }.map(\.key)
        let oldBaselineRoles = baselineEntriesByRole.filter { $0.value == entryID }.map(\.key)
        let targetRole = newRole ?? .arrow

        do {
            guard let updated = try library.updateRole(id: entryID, role: newRole) else { return }

            var restoredOldNames: [String] = []
            for oldRole in oldAppliedRoles where oldRole != targetRole {
                restore(role: oldRole)
                restoredOldNames.append(oldRole.shortBadgeName)
            }
            var baselineChanged = false
            for oldRole in oldBaselineRoles where oldRole != targetRole {
                if baselineEntriesByRole.removeValue(forKey: oldRole) != nil {
                    baselineChanged = true
                }
            }
            if baselineChanged {
                sessionState.setAppliedEntries(baselineEntriesByRole)
                if baselineEntriesByRole.isEmpty && appliedEntryIDsByRole.isEmpty {
                    sessionState.activeSessionApplied = false
                    sessionState.cleanExit = true
                    sessionStore.clearSnapshot()
                }
                sessionStore.save(sessionState)
            }

            if item?.id == entryID {
                if let reloaded = try? makeImportedCursor(entry: updated) {
                    item = reloaded
                    cacheSummary(for: updated, asset: reloaded.asset, needsCalibration: reloaded.needsCalibration)
                }
            }

            let roleLabel = newRole?.displayName ?? AuraL10n.controller("controller.role.unassigned_default")
            if restoredOldNames.isEmpty {
                lifecycleNotice = AuraL10n.controller("controller.role.rebound", updated.fileName, roleLabel)
            } else {
                let joined = restoredOldNames.joined(separator: AuraL10n.controller("controller.separator.list"))
                lifecycleNotice = AuraL10n.controller("controller.role.rebound_restored_old", updated.fileName, roleLabel, joined)
            }
        } catch {
            errorMessage = AuraL10n.controller("controller.role.rebind_failed", error.localizedDescription)
        }
    }

    func updateAnimationSpeed(_ speed: Double) {
        guard let current = item, current.asset.aniFile != nil else { return }
        let clamped = AniFile.clampedSpeed(speed)
        guard abs(current.animationSpeed - clamped) >= 0.001 else { return }

        do {
            guard let updated = try library.updateAnimationSpeed(id: current.id, speed: clamped) else { return }
            let reloaded = try makeImportedCursor(entry: updated)
            item = reloaded

            if isCurrentItemApplied, healthState.canApply, canApply(role: reloaded.targetRole) {
                retryWorkItem?.cancel()
                retryWorkItem = nil
                applyGeneration &+= 1
                let key = cgsKey(for: reloaded.targetRole)
                do {
                    let result = try registerCursorToSystem(
                        reloaded,
                        role: reloaded.targetRole,
                        key: key,
                        refresh: true,
                        allowSnapshotCreation: false
                    )
                    appliedExpectationsByRole[reloaded.targetRole] = result.expectation
                } catch {
                    errorMessage = AuraL10n.controller("controller.animation_speed.refresh_failed", error.localizedDescription)
                }
            }
        } catch {
            errorMessage = AuraL10n.controller("controller.animation_speed.update_failed", error.localizedDescription)
        }
    }

    func updateVisualEffect(_ effect: CursorVisualEffect) {
        guard let current = item, current.visualEffect != effect else { return }

        do {
            guard let updated = try library.updateVisualEffect(id: current.id, effect: effect) else { return }
            let reloaded = try makeImportedCursor(entry: updated)
            item = reloaded
            cacheSummary(for: updated, asset: reloaded.asset, needsCalibration: reloaded.needsCalibration)

            if isCurrentItemApplied, healthState.canApply, canApply(role: reloaded.targetRole) {
                retryWorkItem?.cancel()
                retryWorkItem = nil
                applyGeneration &+= 1
                let key = cgsKey(for: reloaded.targetRole)
                do {
                    let result = try registerCursorToSystem(
                        reloaded,
                        role: reloaded.targetRole,
                        key: key,
                        refresh: true,
                        allowSnapshotCreation: false
                    )
                    appliedExpectationsByRole[reloaded.targetRole] = result.expectation
                } catch {
                    errorMessage = AuraL10n.controller("controller.visual_effect.refresh_failed", error.localizedDescription)
                }
            }
        } catch {
            errorMessage = AuraL10n.controller("controller.visual_effect.update_failed", error.localizedDescription)
        }
    }

    func packGroupEntries(for entryID: UUID) -> [LibraryEntry] {
        guard let target = library.entry(id: entryID),
              let packID = target.packID else { return [] }
        let packEntries = library.entries.filter { $0.packID == packID }
        let distinctSchemes = Set(packEntries.compactMap(\.schemeName))
        if distinctSchemes.count > 1, let schemeName = target.schemeName {
            return packEntries.filter { $0.schemeName == schemeName }
        }
        return packEntries
    }

    func applyVisualEffect(_ effect: CursorVisualEffect, toPackID packID: UUID, schemeName: String? = nil) {
        let packEntries = library.entries.filter { $0.packID == packID }
        let distinctSchemes = Set(packEntries.compactMap(\.schemeName))
        let scopedEntries: [LibraryEntry]
        if distinctSchemes.count > 1, let schemeName {
            scopedEntries = packEntries.filter { $0.schemeName == schemeName }
        } else {
            scopedEntries = packEntries
        }
        let ids = scopedEntries.map(\.id)
        guard !ids.isEmpty else { return }
        applyVisualEffectBatch(
            effect,
            toEntryIDs: ids,
            scopeLabel: AuraL10n.controller("controller.visual_effect.scope.pack"),
            recordUndo: true
        )
    }

    func applyVisualEffectToAllAppliedRoles(_ effect: CursorVisualEffect) {
        let baselineSource = hasActiveAppRuleOverride ? baselineEntriesByRole : appliedEntryIDsByRole
        let ids = Array(Set(baselineSource.values))
        guard !ids.isEmpty else {
            errorMessage = AuraL10n.controller("controller.visual_effect.no_applied_roles")
            return
        }
        applyVisualEffectBatch(
            effect,
            toEntryIDs: ids,
            scopeLabel: AuraL10n.controller("controller.visual_effect.scope.applied"),
            recordUndo: true
        )
    }

    func undoLastBatchVisualEffect() {
        guard let snapshot = lastBatchVisualEffectUndoSnapshot, !snapshot.isEmpty else { return }
        let changedEntries: [LibraryEntry]
        do {
            changedEntries = try library.updateVisualEffects(snapshot)
        } catch {
            errorMessage = AuraL10n.controller("controller.visual_effect.undo_failed", error.localizedDescription)
            return
        }

        lastBatchVisualEffectUndoSnapshot = nil
        guard !changedEntries.isEmpty else {
            lifecycleNotice = AuraL10n.controller("controller.visual_effect.undo_already_restored")
            return
        }
        syncVisualEffectUpdates(
            changedEntries: changedEntries,
            affectedScopeLabel: AuraL10n.controller("controller.visual_effect.scope.undo"),
            restoredCountOverride: changedEntries.count
        )
    }

    private func applyVisualEffectBatch(
        _ effect: CursorVisualEffect,
        toEntryIDs targetIDs: [UUID],
        scopeLabel: String,
        recordUndo: Bool
    ) {
        let uniqueIDs = Array(Set(targetIDs))
        let targetIDSet = Set(uniqueIDs)
        let targetEntries = library.entries.filter { targetIDSet.contains($0.id) }
        guard !targetEntries.isEmpty else { return }

        let baselineSource = hasActiveAppRuleOverride ? baselineEntriesByRole : appliedEntryIDsByRole
        let affectedRoles: [CursorRole] = CursorRole.systemApplicableRoles.filter { role in
            guard let entryID = baselineSource[role], targetIDSet.contains(entryID) else {
                return false
            }
            // 若当前激活了按应用规则临时覆盖，且该角色已被规则接管，则不破坏当前前台规则显示
            if hasActiveAppRuleOverride, appliedEntryIDsByRole[role] != entryID {
                return false
            }
            return true
        }

        // 预检受影响已应用角色，避免无效文件在落盘后才失败
        let normalizedEffect: CursorVisualEffect? = effect.isIdentity ? nil : effect
        if healthState.canApply && !affectedRoles.isEmpty {
            for role in affectedRoles where canApply(role: role) {
                guard let entryID = baselineSource[role],
                      var previewEntry = library.entry(id: entryID) else { continue }
                previewEntry.visualEffect = normalizedEffect
                do {
                    _ = try makeImportedCursor(entry: previewEntry)
                } catch {
                    errorMessage = AuraL10n.controller(
                        "controller.visual_effect.preflight_failed",
                        previewEntry.fileName,
                        error.localizedDescription
                    )
                    return
                }
            }
        }

        var snapshot: [UUID: CursorVisualEffect?]?
        if recordUndo {
            var map: [UUID: CursorVisualEffect?] = [:]
            for entry in targetEntries {
                map[entry.id] = entry.visualEffect
            }
            snapshot = map
        }

        do {
            let changedEntries = try library.updateVisualEffect(forIDs: uniqueIDs, effect: effect)
            guard !changedEntries.isEmpty else {
                lifecycleNotice = AuraL10n.controller("controller.visual_effect.already_at_target", scopeLabel)
                return
            }
            if let snapshot {
                lastBatchVisualEffectUndoSnapshot = snapshot
            }
            syncVisualEffectUpdates(changedEntries: changedEntries, affectedScopeLabel: scopeLabel)
        } catch {
            errorMessage = AuraL10n.controller("controller.visual_effect.batch_failed", error.localizedDescription)
        }
    }

    private func syncVisualEffectUpdates(
        changedEntries: [LibraryEntry],
        affectedScopeLabel: String,
        restoredCountOverride: Int? = nil
    ) {
        let changedIDSet = Set(changedEntries.map(\.id))
        for entry in changedEntries {
            if let reloaded = try? makeImportedCursor(entry: entry) {
                if item?.id == entry.id {
                    item = reloaded
                }
                cacheSummary(for: entry, asset: reloaded.asset, needsCalibration: reloaded.needsCalibration)
            }
        }

        let baselineSource = hasActiveAppRuleOverride ? baselineEntriesByRole : appliedEntryIDsByRole
        let rolesToRefresh = CursorRole.systemApplicableRoles.filter { role in
            guard let entryID = baselineSource[role], changedIDSet.contains(entryID) else {
                return false
            }
            if hasActiveAppRuleOverride, appliedEntryIDsByRole[role] != entryID {
                return false
            }
            return true
        }

        var succeededCount = 0
        var failedRoles: [String] = []
        if healthState.canApply && !rolesToRefresh.isEmpty {
            retryWorkItem?.cancel()
            retryWorkItem = nil
            applyGeneration &+= 1

            for role in rolesToRefresh where canApply(role: role) {
                guard let entryID = baselineSource[role],
                      let updatedEntry = library.entry(id: entryID),
                      let reloaded = try? makeImportedCursor(entry: updatedEntry) else {
                    failedRoles.append(role.shortBadgeName)
                    continue
                }
                let key = cgsKey(for: role)
                do {
                    let result = try registerCursorToSystem(
                        reloaded,
                        role: role,
                        key: key,
                        refresh: false,
                        allowSnapshotCreation: false
                    )
                    appliedExpectationsByRole[role] = result.expectation
                    succeededCount += 1
                } catch {
                    failedRoles.append(role.shortBadgeName)
                }
            }
            if succeededCount > 0 {
                engine.refreshCursor()
            }
        }

        let count = restoredCountOverride ?? changedEntries.count
        if !failedRoles.isEmpty {
            let key = count == 1
                ? "controller.visual_effect.sync_partial_failed.one"
                : "controller.visual_effect.sync_partial_failed.other"
            let joined = failedRoles.joined(separator: AuraL10n.controller("controller.separator.list"))
            errorMessage = AuraL10n.controller(key, affectedScopeLabel, count, joined)
        } else if succeededCount > 0 {
            let key: String
            switch (count == 1, succeededCount == 1) {
            case (true, true):
                key = "controller.visual_effect.sync_updated_and_refreshed.one_one"
            case (true, false):
                key = "controller.visual_effect.sync_updated_and_refreshed.one_other"
            case (false, true):
                key = "controller.visual_effect.sync_updated_and_refreshed.other_one"
            case (false, false):
                key = "controller.visual_effect.sync_updated_and_refreshed.other_other"
            }
            lifecycleNotice = AuraL10n.controller(key, affectedScopeLabel, count, succeededCount)
        } else {
            let key = count == 1
                ? "controller.visual_effect.sync_updated_only.one"
                : "controller.visual_effect.sync_updated_only.other"
            lifecycleNotice = AuraL10n.controller(key, affectedScopeLabel, count)
        }
    }

    func setLeftHandedMode(_ enabled: Bool) {
        guard preferences.isLeftHandedMode != enabled else { return }
        preferences.isLeftHandedMode = enabled
        preferencesStore.save(preferences)

        guard healthState.canApply, !appliedEntryIDsByRole.isEmpty else { return }
        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1
        var refreshedAny = false
        for role in CursorRole.systemApplicableRoles where role.shouldMirrorInLeftHandedMode {
            guard let entryID = appliedEntryIDsByRole[role],
                  let entry = library.entry(id: entryID),
                  let cursor = try? makeImportedCursor(entry: entry),
                  canApply(role: role) else { continue }
            let key = cgsKey(for: role)
            if let result = try? registerCursorToSystem(
                cursor,
                role: role,
                key: key,
                refresh: false,
                allowSnapshotCreation: false
            ) {
                appliedExpectationsByRole[role] = result.expectation
                refreshedAny = true
            }
        }
        if refreshedAny {
            engine.refreshCursor()
            lifecycleNotice = enabled
                ? AuraL10n.controller("controller.left_handed.enabled")
                : AuraL10n.controller("controller.left_handed.disabled")
        }
    }

    func saveCurrentAppliedAsScheme(name: String) {
        // 若处于按应用规则临时覆盖期间，默认以用户基线为保存源，避免临时覆盖污染永久命名方案
        let sourceMap = hasActiveAppRuleOverride
            ? baselineEntriesByRole
            : (!appliedEntryIDsByRole.isEmpty ? appliedEntryIDsByRole : baselineEntriesByRole)
        guard !sourceMap.isEmpty else {
            errorMessage = AuraL10n.controller("controller.scheme.save_no_applied")
            return
        }
        var encoded: [String: UUID] = [:]
        for (role, entryID) in sourceMap where role.isSystemApplicable {
            encoded[role.rawValue] = entryID
        }
        let scheme = SavedCursorScheme(name: name, roleEntries: encoded)
        savedSchemes = SavedSchemeStore.upsert(scheme, in: savedSchemes)
        savedSchemeStore.save(savedSchemes)
        if !hasActiveAppRuleOverride {
            activeSavedSchemeID = scheme.id
        }
        let savedKey = scheme.roleCount == 1
            ? "controller.scheme.saved.one"
            : "controller.scheme.saved.other"
        lifecycleNotice = AuraL10n.controller(savedKey, scheme.name, scheme.roleCount)
    }

    func deleteSavedScheme(id: UUID) {
        if activeAppRule?.mode == .applyScheme, activeAppRule?.targetSchemeID == id {
            exitActiveAppRuleOverride(reason: "scheme_deleted")
        }
        savedSchemes.removeAll { $0.id == id }
        savedSchemeStore.save(savedSchemes)
        if activeSavedSchemeID == id { activeSavedSchemeID = nil }
        if previousSavedSchemeID == id { previousSavedSchemeID = nil }
        let outcome = hotkeyManager?.updateSchemeBinding(nil, for: id)
        hotkeyRegistrationResult = preferences.globalHotkeysEnabled
            ? (outcome?.registrationResult ?? .inactive)
            : .inactive
        var prefsChanged = false
        if preferences.lightSchemeID == id {
            preferences.lightSchemeID = nil
            prefsChanged = true
        }
        if preferences.darkSchemeID == id {
            preferences.darkSchemeID = nil
            prefsChanged = true
        }
        if prefsChanged {
            preferencesStore.save(preferences)
        }
    }

    func refreshAccessibilityPointerConflict() {
        accessibilityPointerConflict = AccessibilityPointerDetector.detectCurrentSystem()
    }

    func openAccessibilityDisplaySettings() {
        if !NSWorkspace.shared.open(AccessibilityPointerDetector.primarySettingsURL) {
            NSWorkspace.shared.open(AccessibilityPointerDetector.fallbackSettingsURL)
        }
    }

    func setCursorScale(_ newScale: Float) {
        guard healthState.canApply else {
            errorMessage = healthState.noticeText ?? AuraL10n.controller("controller.scale.unsupported")
            return
        }
        let clamped = CursorScaleBounds.clamp(newScale)
        let previousScale = engine.currentCursorScale()
        guard engine.setCursorScale(clamped) else {
            errorMessage = AuraL10n.controller("controller.scale.set_failed")
            return
        }
        currentCursorScale = clamped
        if sessionState.originalSystemCursorScale == nil {
            sessionState.originalSystemCursorScale = previousScale
        }
        sessionState.cleanExit = false
        sessionStore.save(sessionState)
    }

    func restoreOriginalCursorScaleIfNeeded(saveSession: Bool = true) {
        guard let original = sessionState.originalSystemCursorScale else { return }
        guard engine.setCursorScale(original) else {
            errorMessage = AuraL10n.controller("controller.scale.restore_failed")
            return
        }
        currentCursorScale = CursorScaleBounds.clamp(engine.currentCursorScale())
        sessionState.originalSystemCursorScale = nil
        if saveSession {
            sessionStore.save(sessionState)
        }
    }

    func setAppearanceAutoSwitchEnabled(_ enabled: Bool) {
        preferences.appearanceAutoSwitchEnabled = enabled
        preferencesStore.save(preferences)
        if enabled {
            if preferences.lightSchemeID == nil && preferences.darkSchemeID == nil {
                lifecycleNotice = AuraL10n.controller("controller.appearance.bind_reminder")
            } else if let app = NSApp {
                let isDark = SystemLifecycleObserver.isDarkAppearance(app.effectiveAppearance)
                handleSystemAppearanceChanged(isDark: isDark)
            }
        }
    }

    func setLightSchemeID(_ id: UUID?) {
        preferences.lightSchemeID = id
        preferencesStore.save(preferences)
    }

    func setDarkSchemeID(_ id: UUID?) {
        preferences.darkSchemeID = id
        preferencesStore.save(preferences)
    }

    func boundSchemeForCurrentAppearance() -> SavedCursorScheme? {
        guard preferences.appearanceAutoSwitchEnabled, let app = NSApp else { return nil }
        let isDark = SystemLifecycleObserver.isDarkAppearance(app.effectiveAppearance)
        let targetID = isDark ? preferences.darkSchemeID : preferences.lightSchemeID
        guard let targetID else { return nil }
        return savedSchemes.first { $0.id == targetID }
    }

    func handleSystemAppearanceChanged(isDark: Bool) {
        guard preferences.appearanceAutoSwitchEnabled, healthState.canApply else { return }
        // 崩溃恢复未确认期间，以及用户处于全系统默认态时保持静默
        guard crashRecoveryNotice == nil else { return }
        guard !appliedEntryIDsByRole.isEmpty || !baselineEntriesByRole.isEmpty else { return }

        let targetID = isDark ? preferences.darkSchemeID : preferences.lightSchemeID
        guard let targetID, let scheme = savedSchemes.first(where: { $0.id == targetID }) else { return }

        let resolved = scheme.resolvedMap()
        guard !resolved.isEmpty else { return }

        // 若当前处于按应用规则临时覆盖态，仅更新基准状态而不打断当前临时覆盖
        if hasActiveAppRuleOverride {
            var newBaseline: [CursorRole: UUID] = [:]
            for (role, entryID) in resolved {
                if let entry = library.entry(id: entryID),
                   let loaded = try? makeImportedCursor(entry: entry),
                   !loaded.needsCalibration,
                   canApply(role: role) {
                    newBaseline[role] = entryID
                }
            }
            if !newBaseline.isEmpty {
                baselineEntriesByRole = newBaseline
                sessionState.setAppliedEntries(newBaseline)
                sessionStore.save(sessionState)
            }
            return
        }

        applySavedScheme(scheme)
    }

    func applySavedScheme(_ scheme: SavedCursorScheme) {
        guard healthState.canApply else {
            errorMessage = healthState.noticeText ?? AuraL10n.controller("controller.scheme.apply_cgs_unavailable")
            return
        }

        let targetMap = scheme.resolvedMap()
        guard !targetMap.isEmpty else {
            errorMessage = AuraL10n.controller("controller.scheme.apply_empty", scheme.name)
            return
        }

        let priorActiveID = activeSavedScheme?.id

        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1
        activeAppRule = nil
        pendingBaselineRestoreAfterHealthRecovery = false

        // 按已应用与基线角色并集清理不在目标方案中的角色，防止覆盖态切换方案残留幽灵基线
        let existingRoles = Set(appliedEntryIDsByRole.keys).union(baselineEntriesByRole.keys)
        let rolesToRemove = existingRoles.filter { targetMap[$0] == nil }
        var removedAnyApplied = false
        for role in rolesToRemove {
            if appliedEntryIDsByRole[role] != nil {
                restoreSingleRoleSafely(key: cgsKey(for: role))
                removedAnyApplied = true
            }
            appliedEntryIDsByRole.removeValue(forKey: role)
            baselineEntriesByRole.removeValue(forKey: role)
            appliedExpectationsByRole.removeValue(forKey: role)
        }

        var appliedCount = 0
        var skippedMissing = 0
        var skippedUncalibrated = 0
        var selectedFirst: LibraryEntry?

        for role in CursorRole.systemApplicableRoles {
            guard let entryID = targetMap[role] else { continue }
            guard let entry = library.entry(id: entryID),
                  let loaded = try? makeImportedCursor(entry: entry),
                  canApply(role: role) else {
                skippedMissing += 1
                if appliedEntryIDsByRole[role] != nil {
                    restoreSingleRoleSafely(key: cgsKey(for: role))
                    removedAnyApplied = true
                }
                appliedEntryIDsByRole.removeValue(forKey: role)
                baselineEntriesByRole.removeValue(forKey: role)
                appliedExpectationsByRole.removeValue(forKey: role)
                continue
            }
            if loaded.needsCalibration {
                skippedUncalibrated += 1
                if appliedEntryIDsByRole[role] != nil {
                    restoreSingleRoleSafely(key: cgsKey(for: role))
                    removedAnyApplied = true
                }
                appliedEntryIDsByRole.removeValue(forKey: role)
                baselineEntriesByRole.removeValue(forKey: role)
                appliedExpectationsByRole.removeValue(forKey: role)
                continue
            }
            if selectedFirst == nil {
                selectedFirst = entry
            }
            let key = cgsKey(for: role)
            let alreadyCustom = appliedEntryIDsByRole[role] != nil
            if let result = try? registerCursorToSystem(
                loaded,
                role: role,
                key: key,
                refresh: false,
                allowSnapshotCreation: !alreadyCustom
            ) {
                appliedEntryIDsByRole[role] = entryID
                baselineEntriesByRole[role] = entryID
                appliedExpectationsByRole[role] = result.expectation
                appliedCount += 1
            } else {
                if appliedEntryIDsByRole[role] != nil {
                    restoreSingleRoleSafely(key: key)
                    removedAnyApplied = true
                }
                appliedEntryIDsByRole.removeValue(forKey: role)
                baselineEntriesByRole.removeValue(forKey: role)
                appliedExpectationsByRole.removeValue(forKey: role)
            }
        }

        if appliedCount > 0 {
            if let priorActiveID, priorActiveID != scheme.id {
                previousSavedSchemeID = priorActiveID
            }
            activeSavedSchemeID = scheme.id
            engine.refreshCursor()
            sessionState.setAppliedEntries(baselineEntriesByRole)
            sessionState.activeSessionApplied = true
            sessionState.cleanExit = false
            sessionState.lastFailureReason = nil
            sessionStore.save(sessionState)
        } else {
            if !rolesToRemove.isEmpty || removedAnyApplied {
                activeSavedSchemeID = nil
            }
            if removedAnyApplied {
                engine.refreshCursor()
            }
            if !rolesToRemove.isEmpty || removedAnyApplied {
                sessionState.setAppliedEntries(baselineEntriesByRole)
                if baselineEntriesByRole.isEmpty {
                    sessionState.activeSessionApplied = false
                    sessionState.cleanExit = true
                    sessionStore.clearSnapshot()
                }
                sessionStore.save(sessionState)
            }
        }

        if let selectedFirst {
            selectEntry(selectedFirst)
        }

        if appliedCount == 0 {
            var reasons: [String] = []
            if skippedUncalibrated > 0 {
                let key = skippedUncalibrated == 1
                    ? "controller.scheme.reason_uncalibrated.one"
                    : "controller.scheme.reason_uncalibrated.other"
                reasons.append(AuraL10n.controller(key, skippedUncalibrated))
            }
            if skippedMissing > 0 {
                let key = skippedMissing == 1
                    ? "controller.scheme.reason_missing.one"
                    : "controller.scheme.reason_missing.other"
                reasons.append(AuraL10n.controller(key, skippedMissing))
            }
            let detail = reasons.isEmpty
                ? AuraL10n.controller("controller.scheme.reason_all_failed")
                : reasons.joined(separator: AuraL10n.controller("controller.separator.comma"))
            errorMessage = AuraL10n.controller("controller.scheme.apply_failed", scheme.name, detail)
            return
        }

        let switchedKey = appliedCount == 1
            ? "controller.scheme.switched.one"
            : "controller.scheme.switched.other"
        var parts = [AuraL10n.controller(switchedKey, scheme.name, appliedCount)]
        if skippedUncalibrated > 0 {
            let key = skippedUncalibrated == 1
                ? "controller.scheme.skipped_uncalibrated.one"
                : "controller.scheme.skipped_uncalibrated.other"
            parts.append(AuraL10n.controller(key, skippedUncalibrated))
        }
        if skippedMissing > 0 {
            let key = skippedMissing == 1
                ? "controller.scheme.reason_missing.one"
                : "controller.scheme.reason_missing.other"
            parts.append(AuraL10n.controller(key, skippedMissing))
        }
        lifecycleNotice = AuraL10n.controller(
            "controller.format.sentence",
            parts.joined(separator: AuraL10n.controller("controller.separator.comma"))
        )
    }

    func applyPackEntriesDirectly(packID: UUID) {
        let samePack = library.entries.filter { $0.packID == packID }
        guard let first = samePack.first(where: { $0.isApplicableInMVP }) ?? samePack.first else { return }
        selectEntry(first)
        applyPackCoreRoles()
    }

    func importBuiltinStarterPack(_ pack: BuiltinStarterPack) {
        let items = pack.cursors.map { cursor in
            PackEntryCommitItem(
                role: cursor.role,
                fileName: cursor.fileName,
                data: cursor.svgData,
                hash: CursorLibrary.hash(cursor.svgData)
            )
        }
        do {
            let summary = try library.addPackEntries(
                packName: pack.name,
                schemeName: pack.schemeName,
                items: items
            )
            let allEntries = summary.addedEntries + summary.keptEntries.map(\.entry)
            for entry in summary.addedEntries {
                if let loaded = try? makeImportedCursor(entry: entry) {
                    cacheSummary(for: entry, asset: loaded.asset, needsCalibration: loaded.needsCalibration)
                }
            }
            if let preferred = allEntries.first(where: { $0.role == .arrow }) ?? allEntries.first {
                selectEntry(preferred)
            }
            if summary.addedEntries.isEmpty {
                lifecycleNotice = AuraL10n.controller("controller.starter_pack.already_in_library", pack.name)
            } else {
                let key = summary.addedEntries.count == 1
                    ? "controller.starter_pack.loaded.one"
                    : "controller.starter_pack.loaded.other"
                lifecycleNotice = AuraL10n.controller(key, pack.name, summary.addedEntries.count)
            }
        } catch {
            errorMessage = AuraL10n.controller("controller.starter_pack.load_failed", error.localizedDescription)
        }
    }

    func importAllBuiltinStarterPacks() {
        var addedTotal = 0
        var firstArrow: LibraryEntry?
        do {
            for pack in BuiltinStarterPacks.all {
                let items = pack.cursors.map { cursor in
                    PackEntryCommitItem(
                        role: cursor.role,
                        fileName: cursor.fileName,
                        data: cursor.svgData,
                        hash: CursorLibrary.hash(cursor.svgData)
                    )
                }
                let summary = try library.addPackEntries(
                    packName: pack.name,
                    schemeName: pack.schemeName,
                    items: items
                )
                addedTotal += summary.addedEntries.count
                for entry in summary.addedEntries {
                    if let loaded = try? makeImportedCursor(entry: entry) {
                        cacheSummary(for: entry, asset: loaded.asset, needsCalibration: loaded.needsCalibration)
                    }
                }
                if firstArrow == nil {
                    let allEntries = summary.addedEntries + summary.keptEntries.map(\.entry)
                    firstArrow = allEntries.first(where: { $0.role == .arrow }) ?? allEntries.first
                }
            }
            if let firstArrow {
                selectEntry(firstArrow)
            }
            if addedTotal == 0 {
                lifecycleNotice = AuraL10n.controller("controller.starter_pack.all_already_in_library")
            } else {
                let key = addedTotal == 1
                    ? "controller.starter_pack.all_loaded.one"
                    : "controller.starter_pack.all_loaded.other"
                lifecycleNotice = AuraL10n.controller(key, addedTotal)
            }
        } catch {
            errorMessage = AuraL10n.controller("controller.starter_pack.load_failed", error.localizedDescription)
        }
    }

    func autoApplyAfterImportIfEnabled(entries: [LibraryEntry]) {
        guard preferences.autoApplyOnDrop, healthState.canApply, !entries.isEmpty else { return }

        var appliedRoles: [String] = []
        var skippedCalibration: [String] = []
        var appliedByRole: [CursorRole: LibraryEntry] = [:]

        for entry in entries {
            let role = entry.role ?? .arrow
            guard role.isSystemApplicable, canApply(role: role) else { continue }
            guard let loaded = try? makeImportedCursor(entry: entry) else { continue }
            if loaded.needsCalibration {
                skippedCalibration.append(role.shortBadgeName)
                continue
            }
            appliedByRole[role] = entry
        }

        for role in CursorRole.systemApplicableRoles {
            guard let entry = appliedByRole[role],
                  let loaded = try? makeImportedCursor(entry: entry) else { continue }
            let key = cgsKey(for: role)
            let alreadyCustom = appliedEntryIDsByRole[role] != nil
            if let result = try? registerCursorToSystem(
                loaded,
                role: role,
                key: key,
                refresh: false,
                allowSnapshotCreation: !alreadyCustom
            ) {
                appliedEntryIDsByRole[role] = entry.id
                baselineEntriesByRole[role] = entry.id
                appliedExpectationsByRole[role] = result.expectation
                appliedRoles.append(role.shortBadgeName)
            }
        }

        if !appliedRoles.isEmpty {
            activeAppRule = nil
            activeSavedSchemeID = nil
            engine.refreshCursor()
            sessionState.setAppliedEntries(baselineEntriesByRole)
            sessionState.activeSessionApplied = true
            sessionState.cleanExit = false
            sessionStore.save(sessionState)
        }

        if !appliedRoles.isEmpty || !skippedCalibration.isEmpty {
            let listSep = AuraL10n.controller("controller.separator.list")
            var notes: [String] = []
            if !appliedRoles.isEmpty {
                notes.append(AuraL10n.controller("controller.auto_apply.part_applied", appliedRoles.joined(separator: listSep)))
            }
            if !skippedCalibration.isEmpty {
                notes.append(AuraL10n.controller("controller.auto_apply.part_skipped_uncalibrated", skippedCalibration.joined(separator: listSep)))
            }
            lifecycleNotice = AuraL10n.controller(
                "controller.format.sentence",
                notes.joined(separator: AuraL10n.controller("controller.separator.sentence_join"))
            )
        }
    }
}
