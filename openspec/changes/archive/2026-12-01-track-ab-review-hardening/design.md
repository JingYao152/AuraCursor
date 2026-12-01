# Design: Track A & Track B Review Hardening

## Scheme State Machine
- `activeSavedScheme` validates `matched.resolvedMap() == appliedEntryIDsByRole` before returning `activeSavedSchemeID`, falling back to map equality.
- `applySavedScheme(_:)` captures `priorActiveID = activeSavedScheme?.id` **before** mutating `appliedEntryIDsByRole`, writes `previousSavedSchemeID = priorActiveID` on success (`appliedCount > 0` and `priorActiveID != scheme.id`), and clears `activeSavedSchemeID = nil` when `appliedCount == 0` after removing roles.
- Manual/batch mutations (`apply(cursor:...)`, `restore(role:)`, `restore()`, `restoreForTermination()`, `autoApplyAfterImportIfEnabled`) clear `activeSavedSchemeID = nil`; `saveCurrentAppliedAsScheme` sets `activeSavedSchemeID = scheme.id`.

## Visual Effect Preview Consistency
- `CursorAssetPreviewView` accepts `animationSpeed` and `visualEffect` and applies both to static and animated frames.
- `HotspotCalibrationView` accepts `visualEffect` and renders `asset.makeMultiRepNSImage(visualEffect:)`.
- `cacheSummary(for:asset:needsCalibration:)` passes `entry.visualEffect ?? .none` to `makeSummary`, and `updateVisualEffect(_:)` refreshes `cacheSummary`.
- `CursorVisualEffect.applySingleFrame` scales shadow `offset` and `blur` relative to a 32px logical baseline so `@2x`/`@3x` Retina cursors keep consistent visual weight.

## Global Hotkey Registration Verification
- `GlobalHotkeyManager.setEnabled(_:)` returns `RegistrationResult(restoreRegistered:cycleRegistered:)`.
- If `InstallEventHandler` fails or neither hotkey registers, `unregister()` rolls back cleanly and `isRegistered` remains `false`.
- `CursorController.setGlobalHotkeysEnabled(_:)` inspects the result to show full success, partial conflict, or full conflict feedback.
- `restoreForTermination()` explicitly disables `hotkeyManager`.
