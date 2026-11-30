## 1. 核心角色模型与 CGS 键名映射扩展

- [x] 1.1 更新 `spike/Sources/AuraCursorCore/CursorRole.swift`：新增 `CGSKeySpec`、`cgsKeySpec`、`systemApplicableRoles`（全部 13 个可映射角色）、`isSystemApplicable`，更新 `isApplicableInMVP` 指向 `isSystemApplicable`，并补全全部 13 个角色的 `applyActionTitle` 与 `restoreActionTitle`
- [x] 1.2 更新 `spike/Sources/AuraSpike/CursorEngine.swift`：扩展 `defaultKeys` 包含全部 13 个可应用角色的 CGS 键名

## 2. 会话存储、控制器与诊断链路多角色支持

- [x] 2.1 更新 `app/Sources/CursorSessionStore.swift`：`resolvedEntriesByRole` 与 `setAppliedEntries` 支持全部 `CursorRole.systemApplicableRoles`
- [x] 2.2 更新 `app/Sources/CursorController.swift`：`runHealthCheck()` 逐一探测全部 13 个可应用角色，`appliedRolesOrdered`、`cgsKey(for:)`、崩溃恢复、启动恢复、条目移除与 `applyPackRoles()`（一键应用本包全部可应用角色）全面支持 13 角色
- [x] 2.3 更新 `app/Sources/CursorController+Diagnostics.swift`：诊断包导出全部 13 个角色的 CGS 探测快照

## 3. 桌面端与菜单栏多角色交互升级

- [x] 3.1 更新 `app/Sources/ContentView.swift`：更新空态引导文案、检查器不可应用提示、整包一键应用按钮文案（“应用本包全部角色（N）”）与确认弹窗文案，以及顶部状态胶囊在 >3 角色时的紧凑展示
- [x] 3.2 更新 `app/Sources/MenuBarView.swift`：已应用角色 >3 个时提供紧凑状态摘要与“按角色恢复”子菜单，保持“恢复全部系统光标”在一级菜单立即可用

## 4. 单元测试与端到端构建验证

- [x] 4.1 新增 `spike/Tests/AuraCursorCoreTests/CursorRoleMappingTests.swift`，验证 13 个可应用角色的 CGS 键名唯一性、非空文案、4 个不可映射角色返回 `nil` 与排序逻辑
- [x] 4.2 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate multi-role-system-apply` 确认全部通过
