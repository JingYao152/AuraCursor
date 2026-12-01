## Context

保持 `MenuBarExtra(.menu)` 原生菜单栏架构（零内存常驻弹窗开销），在控制器层补齐活跃/上一套方案追踪，将高频控制直接映射到菜单栏。

## Decisions

1. **活跃方案推导**：`activeSavedScheme` 仅在 `!appliedEntryIDsByRole.isEmpty` 时有效，优先匹配 `activeSavedSchemeID`，否则按 `resolvedMap() == appliedEntryIDsByRole` 自动识别，确保热键切换与手动应用均能准确高亮。
2. **原生选中态**：菜单栏“切换已保存方案”子菜单使用 SwiftUI `Picker` + `.pickerStyle(.inline)`，由 AppKit 自动绘制原生左侧勾号。
