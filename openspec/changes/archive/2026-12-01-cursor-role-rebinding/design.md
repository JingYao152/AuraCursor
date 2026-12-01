## Context

依托既有的 `LibraryEntry.role: CursorRole?` 字段实现非破坏性角色重绑定，无需修改 `library.json` 磁盘格式，100% 向后兼容。

## Decisions

1. **存储层**：`CursorLibrary.updateRole(id:role:)` 采用与 `updateHotspot` / `updateLogicalSize` 一致的 copy-on-write + atomic `save` 模式。
2. **控制器安全不变量**：若条目原在 `appliedEntryIDsByRole` 中绑定了旧角色 `oldRole` 且 `oldRole != (newRole ?? .arrow)`，先调用 `restore(role: oldRole)` 清理旧角色系统映射与基线，不静默自动写入新角色（遵守“仅在用户显式点击应用后修改系统光标”的安全原则）。
3. **UI 入口**：
   - `LibrarySidebarView` 右键菜单增加 `Menu("指定系统角色")`（内嵌原生 `Picker` 列出全部 13 个 `CursorRole.systemApplicableRoles` 及“未指定（默认箭头）”）。
   - `CursorInspectorBar` 元数据行中的角色标签升级为可点击 `Menu`，未指定角色时显示可点击的“指定角色”徽章，点击即可快速切换。
