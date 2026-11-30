import AppKit
import Foundation

extension CursorController {
    var hasActiveAppRuleOverride: Bool {
        activeAppRule != nil
    }

    var availablePacksForRules: [(id: UUID, name: String)] {
        var seen: Set<UUID> = []
        var result: [(id: UUID, name: String)] = []
        for entry in library.entries {
            guard let packID = entry.packID, !seen.contains(packID) else { continue }
            let packApplicable = library.entries.contains { $0.packID == packID && ($0.role?.isSystemApplicable ?? true) }
            guard packApplicable else { continue }
            seen.insert(packID)
            let name = entry.schemeName.map { "\(entry.packName ?? "指针包") · \($0)" } ?? (entry.packName ?? "指针包")
            result.append((id: packID, name: name))
        }
        return result
    }

    func setAppRulesGlobalEnabled(_ enabled: Bool) {
        guard appRuleConfig.isEnabled != enabled else { return }
        appRuleConfig.isEnabled = enabled
        appRuleStore.save(appRuleConfig)
        if !enabled {
            exitActiveAppRuleOverride(reason: "global_disabled")
        } else {
            let frontmost = NSWorkspace.shared.frontmostApplication
            handleFrontmostAppChanged(bundleID: frontmost?.bundleIdentifier, appName: frontmost?.localizedName)
        }
    }

    func upsertAppRule(_ rule: AppCursorRule) {
        appRuleConfig.rules = AppCursorRuleEngine.upsert(rule, in: appRuleConfig.rules)
        appRuleStore.save(appRuleConfig)
        reEvaluateCurrentFrontmostApp()
    }

    func toggleAppRule(id: UUID, enabled: Bool) {
        guard let index = appRuleConfig.rules.firstIndex(where: { $0.id == id }) else { return }
        appRuleConfig.rules[index].isEnabled = enabled
        appRuleStore.save(appRuleConfig)
        reEvaluateCurrentFrontmostApp()
    }

    func removeAppRule(id: UUID) {
        appRuleConfig.rules.removeAll { $0.id == id }
        appRuleStore.save(appRuleConfig)
        if activeAppRule?.id == id {
            exitActiveAppRuleOverride(reason: "rule_removed")
        }
    }

    func addRecommendedPreset(_ preset: AppCursorRulePreset) {
        let rule = AppCursorRule(
            bundleIdentifier: preset.bundleIdentifier,
            appName: preset.appName,
            mode: preset.defaultMode,
            isEnabled: true
        )
        upsertAppRule(rule)
    }

    func reEvaluateCurrentFrontmostApp() {
        let frontmost = NSWorkspace.shared.frontmostApplication
        handleFrontmostAppChanged(bundleID: frontmost?.bundleIdentifier, appName: frontmost?.localizedName)
    }

    func handleFrontmostAppChanged(bundleID: String?, appName: String?) {
        let selfBundleID = Bundle.main.bundleIdentifier
        if let bundleID, let selfBundleID,
           AppCursorRuleEngine.normalizeBundleID(bundleID) == AppCursorRuleEngine.normalizeBundleID(selfBundleID) {
            return
        }

        let matched = AppCursorRuleEngine.matchingRule(
            for: bundleID,
            selfBundleID: selfBundleID,
            config: appRuleConfig
        )

        if matched?.id == activeAppRule?.id && matched == activeAppRule {
            return
        }

        if let rule = matched {
            enterAppRuleOverride(rule)
        } else if activeAppRule != nil {
            exitActiveAppRuleOverride(reason: "app_left")
        }
    }

    private func enterAppRuleOverride(_ rule: AppCursorRule) {
        guard healthState.canApply else { return }
        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1

        switch rule.mode {
        case .fallbackToSystem:
            if !appliedEntryIDsByRole.isEmpty {
                restoreAllSystemCursorsSafely(clearPersistentSnapshot: true)
                appliedEntryIDsByRole = [:]
                appliedExpectationsByRole = [:]
            }
            activeAppRule = rule
            diagnosticLogger.log(
                kind: .lifecycleEvent,
                status: "app_rule_fallback",
                detail: "fallbackToSystem"
            )

        case .applyEntry:
            guard let entryID = rule.targetEntryID,
                  let entry = library.entry(id: entryID),
                  let cursor = try? makeImportedCursor(entry: entry),
                  canApply(role: cursor.targetRole) else {
                diagnosticLogger.log(
                    kind: .lifecycleEvent,
                    status: "app_rule_skipped",
                    detail: "target entry unavailable"
                )
                return
            }
            applyTemporaryOverrideMap([cursor.targetRole: entry], rule: rule)

        case .applyPack:
            guard let packID = rule.targetPackID else { return }
            let packEntries = library.entries.filter { $0.packID == packID }
            var map: [CursorRole: LibraryEntry] = [:]
            for role in CursorRole.systemApplicableRoles where canApply(role: role) {
                if let match = packEntries.first(where: { $0.role == role }) {
                    map[role] = match
                }
            }
            guard !map.isEmpty else {
                diagnosticLogger.log(
                    kind: .lifecycleEvent,
                    status: "app_rule_skipped",
                    detail: "target pack unavailable"
                )
                return
            }
            applyTemporaryOverrideMap(map, rule: rule)
        }
    }

    private func applyTemporaryOverrideMap(_ targetMap: [CursorRole: LibraryEntry], rule: AppCursorRule) {
        let rolesToRemove = appliedEntryIDsByRole.keys.filter { targetMap[$0] == nil }
        for role in rolesToRemove {
            restoreSingleRoleSafely(key: cgsKey(for: role))
            appliedEntryIDsByRole.removeValue(forKey: role)
            appliedExpectationsByRole.removeValue(forKey: role)
        }

        var appliedAny = false
        for role in CursorRole.systemApplicableRoles {
            guard let entry = targetMap[role],
                  let cursor = try? makeImportedCursor(entry: entry) else { continue }
            let key = cgsKey(for: role)
            let alreadyCustom = appliedEntryIDsByRole[role] != nil
            if let result = try? registerCursorToSystem(
                cursor,
                role: role,
                key: key,
                refresh: false,
                allowSnapshotCreation: !alreadyCustom
            ) {
                appliedEntryIDsByRole[role] = entry.id
                appliedExpectationsByRole[role] = result.expectation
                appliedAny = true
            }
        }
        if appliedAny {
            engine.refreshCursor()
        }
        activeAppRule = rule
        diagnosticLogger.log(
            kind: .lifecycleEvent,
            status: "app_rule_applied",
            count: appliedEntryIDsByRole.count,
            detail: rule.mode.rawValue
        )
    }

    func exitActiveAppRuleOverride(reason: String) {
        guard activeAppRule != nil else { return }
        activeAppRule = nil
        retryWorkItem?.cancel()
        retryWorkItem = nil
        applyGeneration &+= 1

        if baselineEntriesByRole.isEmpty {
            if !appliedEntryIDsByRole.isEmpty {
                restoreAllSystemCursorsSafely(clearPersistentSnapshot: true)
                appliedEntryIDsByRole = [:]
                appliedExpectationsByRole = [:]
            }
            diagnosticLogger.log(
                kind: .lifecycleEvent,
                status: "app_rule_cleared",
                detail: reason
            )
            return
        }

        guard healthState.canApply else { return }

        let rolesToRemove = appliedEntryIDsByRole.keys.filter { baselineEntriesByRole[$0] == nil }
        for role in rolesToRemove {
            restoreSingleRoleSafely(key: cgsKey(for: role))
            appliedEntryIDsByRole.removeValue(forKey: role)
            appliedExpectationsByRole.removeValue(forKey: role)
        }

        var restoredAny = false
        for role in CursorRole.systemApplicableRoles {
            guard let entryID = baselineEntriesByRole[role],
                  let entry = library.entry(id: entryID),
                  let cursor = try? makeImportedCursor(entry: entry),
                  !cursor.needsCalibration,
                  canApply(role: role) else { continue }
            let key = cgsKey(for: role)
            let alreadyCustom = appliedEntryIDsByRole[role] != nil
            if let result = try? registerCursorToSystem(
                cursor,
                role: role,
                key: key,
                refresh: false,
                allowSnapshotCreation: !alreadyCustom
            ) {
                appliedEntryIDsByRole[role] = entryID
                appliedExpectationsByRole[role] = result.expectation
                restoredAny = true
            }
        }
        if restoredAny {
            engine.refreshCursor()
        }
        diagnosticLogger.log(
            kind: .lifecycleEvent,
            status: "app_rule_baseline_restored",
            count: appliedEntryIDsByRole.count,
            detail: reason
        )
    }
}
