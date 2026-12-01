## Why

大量开源 `.ani`、GIF 与 Linux Xcursor 动画光标原始帧率差异极大（有的过快晃眼，有的过慢卡顿），用户此前无法在应用内微调播放速度，只能借助外部工具重打包。

## What Changes

- 在 `AniFile` 中新增 `speedPresets`（`0.5×`、`0.75×`、`1.0×`、`1.5×`、`2.0×`）、`clampedSpeed(_:)` 与 `makeSpriteSheet(maxFrames:speedMultiplier:)`，并补充单元测试。
- 在 `LibraryEntry` 中向后兼容新增可选字段 `animationSpeed: Double?` 与 `CursorLibrary.updateAnimationSpeed(id:speed:)`。
- 在 `ImportedCursor`、`CursorController`、`CursorPlaygroundView` 与 `CursorController+Cape` 中全链路透传 `animationSpeed`：试玩舞台即时预览、已应用角色实时热刷新、导出 `.cape` 同步保留调速后的帧延迟。
- 在 `CursorInspectorBar` 为动画光标新增与 SVG 逻辑尺寸同风格的“播放倍速”快捷切换行。

## Capabilities

### New Capabilities
- `cursor-animation-speed`: 动画光标非破坏性播放倍速调节、持久化、实时预览与 `.cape` 导出透传。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/AniFile.swift`
- `spike/Tests/AuraCursorCoreTests/AniFileTests.swift`
- `app/Sources/CursorLibrary.swift`
- `app/Sources/CursorController.swift`
- `app/Sources/CursorController+Preferences.swift`
- `app/Sources/CursorController+Cape.swift`
- `app/Sources/CursorPlaygroundView.swift`
- `app/Sources/CursorInspectorBar.swift`
