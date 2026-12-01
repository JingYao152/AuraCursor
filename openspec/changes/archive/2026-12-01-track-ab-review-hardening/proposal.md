# Proposal: Track A & Track B Review Hardening

## Why
Code review of Track A (`cursor-role-rebinding`, `cursor-animation-speed`, `cursor-visual-tinting`) and Track B (`builtin-starter-packs`, `global-emergency-hotkeys`, `menubar-quick-switcher`) uncovered 3 P1 functional/state/visual bugs and 5 P2 polish/robustness issues:
- `activeSavedSchemeID` / `previousSavedSchemeID` desynchronize across manual applies, restores, scheme saves, and restarts.
- `CursorVisualEffect` changes do not propagate to the stage hotspot loupe, sidebar thumbnails, or hotspot calibration canvas.
- `GlobalHotkeyManager` ignores `RegisterEventHotKey` `OSStatus` failures and reports success even when shortcuts collide.
- Retina shadow scaling, double menu chevron, unbound appearance auto-switch feedback, termination hotkey cleanup, and empty-baseline session state after role rebind need tightening.

## What Changes
- Fix `activeSavedScheme` validation and `previousSavedSchemeID` capture ordering across `CursorController` and `CursorController+Preferences`.
- Propagate `visualEffect` (and `animationSpeed`) to `CursorAssetPreviewView`, `HotspotCalibrationView`, and `CursorController.cacheSummary`.
- Check Carbon `OSStatus` in `GlobalHotkeyManager` and surface conflict notices in `CursorController`.
- Scale shadow offset/blur proportionally for Retina images in `CursorVisualEffect`, log/surface hot-reload errors, remove duplicate chevron in `CursorInspectorBar`, show unbound-scheme hint in `MenuBarView`, clean up hotkeys on termination, and sync `sessionState.activeSessionApplied` when role rebinding clears the last baseline role.
