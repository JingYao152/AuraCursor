## Purpose

提升 AuraCursor 菜单栏常驻操作效率，让用户无需打开主窗口即可查看当前激活方案、一键切回上一套方案，并直接切换浅/深色外观自动联动与全局热键开关。

## ADDED Requirements

### Requirement: 活跃方案与上一套方案状态追踪
`CursorController` MUST 追踪 `activeSavedSchemeID` 与 `previousSavedSchemeID`；当 `applySavedScheme(_:)` 成功应用新方案且与当前活跃方案不同时，MUST 将旧活跃方案记录为 `previousSavedSchemeID`；当用户删除对应方案时 MUST 同步清理引用，防止悬空 ID。

#### Scenario: 在两套命名方案间切换后可一键切回上一套方案
- **WHEN** 用户先应用方案 A、再切换至方案 B，随后在菜单栏点击“切回上一套方案：A”
- **THEN** 控制器调用 `applySavedScheme(A)` 切回方案 A，并将方案 B 记录为新的上一套方案

### Requirement: 菜单栏快捷状态与原生方案切换体验
`MenuBarView` MUST 在顶部状态区显示当前激活方案（若存在）与浅/深色外观联动状态，在方案子菜单中通过原生 `Picker` 标识当前选中方案，并直接暴露“跟随系统浅/深色自动切换”与“全局热键（⌘⌥⇧R / ⌘⌥⇧S）”开关。

#### Scenario: 菜单栏直达全部高频开关且零警告构建
- **WHEN** 构建 Debug 与 Release 配置
- **THEN** 0 警告、0 错误通过，菜单栏保持原生 `MenuBarExtra(.menu)` 轻量交互
