## Why

用户单独导入 `.cur`、`.ani`、`.svg`、`.png`、`.gif` 或未命中命名映射的 Xcursor 文件时，条目默认 `role == nil`（仅能应用到系统箭头）；此外用户混搭多个来源的光标时，常希望把某个素材指派为手型、文本、等待或调整等 13 个原生 macOS 角色之一。

## What Changes

- 在 `CursorLibrary` 新增 `updateRole(id:role:)`，持久化修改 `LibraryEntry.role`。
- 在 `CursorController` 新增 `rebindEntryRole(entryID:to:)`：更新库条目并刷新当前选中项，若该条目原已以不同角色应用于系统光标，则安全恢复原角色以防状态漂移，并给出清晰提示。
- 在 `LibrarySidebarView` 右键菜单与 `CursorInspectorBar` 角色徽章处提供“指定系统角色”原生菜单（支持 13 个原生 macOS 角色及“未指定（默认箭头）”）。

## Capabilities

### New Capabilities
- `cursor-role-rebinding`: 光标库条目系统角色重绑定与状态一致性维护。

### Modified Capabilities
- 无

## Impact

- `app/Sources/CursorLibrary.swift`
- `app/Sources/CursorController+Preferences.swift`
- `app/Sources/LibrarySidebarView.swift`
- `app/Sources/CursorInspectorBar.swift`
