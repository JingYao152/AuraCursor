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

    func setLeftHandedMode(_ enabled: Bool) {
        guard preferences.isLeftHandedMode != enabled else { return }
        preferences.isLeftHandedMode = enabled
        preferencesStore.save(preferences)

        guard healthState.canApply, !appliedEntryIDsByRole.isEmpty else { return }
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
            lifecycleNotice = enabled ? "已开启左撇子镜像模式并刷新方向性光标。" : "已关闭左撇子镜像模式并还原原始朝向。"
        }
    }

    func saveCurrentAppliedAsScheme(name: String) {
        let sourceMap = !appliedEntryIDsByRole.isEmpty ? appliedEntryIDsByRole : baselineEntriesByRole
        guard !sourceMap.isEmpty else {
            errorMessage = "当前没有已应用的系统光标，无法保存为方案。"
            return
        }
        var encoded: [String: UUID] = [:]
        for (role, entryID) in sourceMap where role.isSystemApplicable {
            encoded[role.rawValue] = entryID
        }
        let scheme = SavedCursorScheme(name: name, roleEntries: encoded)
        savedSchemes = SavedSchemeStore.upsert(scheme, in: savedSchemes)
        savedSchemeStore.save(savedSchemes)
        lifecycleNotice = "已保存方案“\(scheme.name)”（共 \(scheme.roleCount) 个角色）。"
    }

    func deleteSavedScheme(id: UUID) {
        savedSchemes.removeAll { $0.id == id }
        savedSchemeStore.save(savedSchemes)
    }

    func applySavedScheme(_ scheme: SavedCursorScheme) {
        guard healthState.canApply else {
            errorMessage = healthState.noticeText ?? "当前系统不支持 CGS 光标替换。"
            return
        }

        let targetMap = scheme.resolvedMap()
        guard !targetMap.isEmpty else {
            errorMessage = "方案“\(scheme.name)”中没有可应用的角色。"
            return
        }

        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1
        activeAppRule = nil

        // 先恢复不在目标方案中的已应用角色
        let rolesToRemove = appliedEntryIDsByRole.keys.filter { targetMap[$0] == nil }
        for role in rolesToRemove {
            restoreSingleRoleSafely(key: cgsKey(for: role))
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
                continue
            }
            if loaded.needsCalibration {
                skippedUncalibrated += 1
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
            }
        }

        if appliedCount > 0 {
            engine.refreshCursor()
            sessionState.setAppliedEntries(baselineEntriesByRole)
            sessionState.activeSessionApplied = true
            sessionState.cleanExit = false
            sessionState.lastFailureReason = nil
            sessionStore.save(sessionState)
        } else if !rolesToRemove.isEmpty {
            sessionState.setAppliedEntries(baselineEntriesByRole)
            if baselineEntriesByRole.isEmpty {
                sessionState.activeSessionApplied = false
                sessionState.cleanExit = true
                sessionStore.clearSnapshot()
            }
            sessionStore.save(sessionState)
        }

        if let selectedFirst {
            selectEntry(selectedFirst)
        }

        var parts = ["已切换方案“\(scheme.name)”（应用 \(appliedCount) 个角色）"]
        if skippedUncalibrated > 0 {
            parts.append("跳过 \(skippedUncalibrated) 个未校准项")
        }
        if skippedMissing > 0 {
            parts.append("\(skippedMissing) 个条目已不存在")
        }
        lifecycleNotice = parts.joined(separator: "，") + "。"
    }

    func applyPackEntriesDirectly(packID: UUID) {
        let samePack = library.entries.filter { $0.packID == packID }
        guard let first = samePack.first(where: { $0.isApplicableInMVP }) ?? samePack.first else { return }
        selectEntry(first)
        applyPackCoreRoles()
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
            engine.refreshCursor()
            sessionState.setAppliedEntries(baselineEntriesByRole)
            sessionState.activeSessionApplied = true
            sessionState.cleanExit = false
            sessionStore.save(sessionState)
        }

        if !appliedRoles.isEmpty || !skippedCalibration.isEmpty {
            var notes: [String] = []
            if !appliedRoles.isEmpty {
                notes.append("已按“拖入后自动应用”启用 \(appliedRoles.joined(separator: "、"))")
            }
            if !skippedCalibration.isEmpty {
                notes.append("已跳过热点越界未校准项（\(skippedCalibration.joined(separator: "、"))）")
            }
            lifecycleNotice = notes.joined(separator: "；") + "。"
        }
    }
}
