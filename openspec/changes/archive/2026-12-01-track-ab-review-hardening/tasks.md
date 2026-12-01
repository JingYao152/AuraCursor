# Tasks: Track A & Track B Review Hardening

- [x] Fix `CursorVisualEffect` Retina shadow scaling and add unit tests
- [x] Harden `GlobalHotkeyManager` `OSStatus` checks, rollback, and Swift 6 safe `deinit`
- [x] Fix `activeSavedSchemeID` / `previousSavedSchemeID` state machine in `CursorController` & `CursorController+Preferences`
- [x] Propagate `visualEffect` (and `animationSpeed`) to `cacheSummary`, `CursorAssetPreviewView`, `CursorPlaygroundView`, `HotspotCalibrationView`, and `ContentView`
- [x] Surface hot-reload errors, remove duplicate chevron in `CursorInspectorBar`, add unbound appearance notice in `MenuBarView`, sync `rebindEntryRole` empty-baseline session state
- [x] Run `swift test`, Debug & Release `xcodebuild`, `openspec validate --specs`, archive & commit
