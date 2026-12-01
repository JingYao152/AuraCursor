## Why

许多开源光标仅有单一黑白配色，用户在切换浅色/深色桌面或高对比度壁纸时，往往需要借助外部图像软件重新上色或加阴影。提供纯 CoreGraphics 的非破坏性实时着色与柔和阴影，可让用户在 AuraCursor 内一键调色并直接应用或导出为 `.cape`。

## What Changes

- 在 `AuraCursorCore` 新增 `CursorVisualEffect.swift`（纯 CoreGraphics 离线着色与柔和阴影管线，支持单图与多帧垂直 sprite sheet 帧隔离渲染、Hex 校验与向后兼容 `Codable`），并新增单元测试 `CursorVisualEffectTests.swift`。
- 在 `LibraryEntry` 中向后兼容新增可选字段 `visualEffect: CursorVisualEffect?` 与 `CursorLibrary.updateVisualEffect(id:effect:)`。
- 在 `ImportedCursor`、`CursorController`、`CursorPlaygroundView` 与 `CursorController+Cape` 全链路透传 `visualEffect`：试玩舞台即时预览、已应用系统光标实时热刷新、导出 `.cape` 同步烘焙调色效果。
- 在 `CursorInspectorBar` 新增紧凑的“外观着色”调色点预设与“柔和阴影”开关。

## Capabilities

### New Capabilities
- `cursor-visual-tinting`: 非破坏性离线光标实时着色、柔和阴影增强与全链路应用/导出。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/CursorVisualEffect.swift`
- `spike/Tests/AuraCursorCoreTests/CursorVisualEffectTests.swift`
- `app/Sources/CursorLibrary.swift`
- `app/Sources/CursorController.swift`
- `app/Sources/CursorController+Preferences.swift`
- `app/Sources/CursorController+Cape.swift`
- `app/Sources/CursorPlaygroundView.swift`
- `app/Sources/CursorInspectorBar.swift`
