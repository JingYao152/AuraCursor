# track-ab-review-hardening Specification

## Purpose
TBD - created by archiving change track-ab-review-hardening. Update Purpose after archive.

## Requirements

### Requirement: Active Saved Scheme State Consistency
The controller SHALL keep `activeSavedSchemeID` and `previousSavedSchemeID` consistent with `appliedEntryIDsByRole` across all scheme applications, saves, manual cursor applications, and restores.

#### Scenario: Switching from a restarted or newly saved scheme records previous scheme
- **WHEN** the user applies a saved scheme while another scheme is active (even if `activeSavedSchemeID` was nil after restart)
- **THEN** `previousSavedSchemeID` captures the prior active scheme before `appliedEntryIDsByRole` is mutated

#### Scenario: Manual apply or restore invalidates stale active scheme
- **WHEN** the user manually applies a different cursor, restores a single role, or restores all cursors
- **THEN** `activeSavedSchemeID` is cleared and `activeSavedScheme` only matches a scheme whose role map equals `appliedEntryIDsByRole`

### Requirement: Visual Effect Preview Parity
All cursor preview surfaces (stage hover cursor, stage hotspot loupe, library sidebar thumbnails, and hotspot calibration canvas) SHALL reflect the entry's active `CursorVisualEffect`.

#### Scenario: Updating visual effect refreshes thumbnails and loupe
- **WHEN** the user changes tint or shadow via `updateVisualEffect(_:)`
- **THEN** the sidebar thumbnail cache, stage loupe preview, and hotspot calibration preview all display the updated visual effect

### Requirement: Verified Global Hotkey Registration
`GlobalHotkeyManager` SHALL inspect Carbon `OSStatus` return codes when installing handlers and registering hotkeys, roll back on total failure, and report partial or full registration conflicts to the user.

#### Scenario: Hotkey conflict surfaces clear feedback
- **WHEN** one or both Carbon `RegisterEventHotKey` calls return a non-`noErr` status
- **THEN** the manager reports the exact registration status and `CursorController` informs the user rather than reporting full success
