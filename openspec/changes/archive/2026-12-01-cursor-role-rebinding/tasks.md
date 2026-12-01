## 1. 存储与控制器实现

- [x] 1.1 在 `app/Sources/CursorLibrary.swift` 新增 `updateRole(id:role:)`
- [x] 1.2 在 `app/Sources/CursorController+Preferences.swift` 新增 `rebindEntryRole(entryID:to:)` 并处理已应用旧角色的安全恢复与视图刷新

## 2. UI 入口接入

- [x] 2.1 在 `app/Sources/LibrarySidebarView.swift` 右键菜单新增原生 `Picker` 角色重绑定子菜单
- [x] 2.2 在 `app/Sources/CursorInspectorBar.swift` 将角色徽章升级为可交互角色重绑定 `Menu`

## 3. 验证、同步主 Spec、归档与提交

- [x] 3.1 运行 `swift test --disable-sandbox`、Debug / Release `xcodebuild` 与 `openspec validate cursor-role-rebinding --type change`
- [x] 3.2 同步主 Spec、归档并按主题提交到 Git
