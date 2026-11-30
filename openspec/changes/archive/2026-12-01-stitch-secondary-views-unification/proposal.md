## Why

首轮 Stitch 前端重构已建立 `.stitch/DESIGN.md`、`AuraDesignTokens.swift` 并完成了主窗口 `ContentView.swift` 的模块化拆分，但二级工作台与弹窗视图（`CursorPlaygroundView`、`HotspotCalibrationView`、`AppRulesSheet`、`ImportReportView`、`FirstLaunchDisclosureView`、`SchemePickerSheet`）仍存在大量散落的硬编码圆角、间距、手写胶囊徽章与不一致的弹窗头尾样式（例如 `AppRulesSheet` 缺少统一的窗口玻璃材质背景）。

## What Changes

- 扩展 `.stitch/DESIGN.md` 与 `app/Sources/AuraDesignTokens.swift`，补充二级视图与弹窗复用组件：`AuraSheetHeader`、`AuraSectionHeader`、`AuraStatusDot` 及语义色令牌（`AuraPalette.info`、`AuraPalette.crosshair`）。
- 将 `CursorPlaygroundView.swift`、`HotspotCalibrationView.swift`、`AppRulesSheet.swift`、`ImportReportView.swift`、`FirstLaunchDisclosureView.swift`、`SchemePickerSheet.swift` 全部迁移至 `AuraDesignTokens` 令牌与统一组件。
- 为 `AppRulesSheet` 补齐 `.auraWindowGlassBackground()`，使全部弹窗在 macOS 15 / 26 与“降低透明度”模式下保持一致的材质层级。

## Capabilities

### New Capabilities
- `stitch-secondary-views-unification`: 统一全部二级视图与弹窗的 Stitch 设计令牌、弹窗头尾组件、状态指示与材质层级。

### Modified Capabilities
- 无（100% 保持既有交互、快捷键、无障碍标签与业务逻辑不变）。

## Impact

- `.stitch/DESIGN.md`
- `app/Sources/AuraDesignTokens.swift`
- `app/Sources/CursorPlaygroundView.swift`
- `app/Sources/HotspotCalibrationView.swift`
- `app/Sources/AppRulesSheet.swift`
- `app/Sources/ImportReportView.swift`
- `app/Sources/FirstLaunchDisclosureView.swift`
- `app/Sources/SchemePickerSheet.swift`
