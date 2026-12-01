## Why

当用户处于全屏应用、游戏或隐藏主窗口状态时，若遇到某套光标不清晰或想快速切换配色方案，每次都要先点开菜单栏或切回主窗口效率较低；同时 AuraCursor 坚持零 TCC 权限红线，不能申请“辅助功能”或“输入监控”。

## What Changes

- 新增 `app/Sources/GlobalHotkeyManager.swift`，基于 macOS 原生 `Carbon.HIToolbox`（`RegisterEventHotKey`，零 TCC 权限）注册两条防冲突全局快捷键：
  - `⌘⌥⇧R`：紧急恢复全部系统默认光标
  - `⌘⌥⇧S`：在已保存命名方案间顺序循环切换
- 在 `AuraPreferences` 中向后兼容新增 `globalHotkeysEnabled: Bool`（默认 `true`），并在 `PreferencesAndSchemesTests.swift` 补充向后兼容解码与往返测试。
- 在 `CursorController`、`ContentView` 工具栏菜单与 `MenuBarView` 中接入全局热键开关与快捷触发反馈。

## Capabilities

### New Capabilities
- `global-emergency-hotkeys`: 零 TCC 权限的全局紧急恢复与方案循环切换热键。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/UserPreferences.swift`
- `spike/Tests/AuraCursorCoreTests/PreferencesAndSchemesTests.swift`
- `app/project.yml`
- `app/Sources/GlobalHotkeyManager.swift`
- `app/Sources/CursorController.swift`
- `app/Sources/CursorController+Preferences.swift`
- `app/Sources/ContentView.swift`
