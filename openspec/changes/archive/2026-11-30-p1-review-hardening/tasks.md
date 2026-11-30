## 1. 状态一致性与文案修复

- [x] 1.1 更新 `app/Sources/CursorController.swift`：`removeEntry(_:)` 与 `apply(...)` 失败回退分支同步维护 `baselineEntriesByRole`；`applyPackCoreRoles()` 不可读文案统一为“角色文件无法读取”
- [x] 1.2 更新 `app/Sources/MenuBarView.swift`：在 `fallbackToSystem` 临时回退且存在基准光标时，允许用户直接点击“取消离开后自动恢复”清空基准状态

## 2. 规则目标失效校验与 UI 重绑

- [x] 2.1 更新 `spike/Sources/AuraCursorCore/AppCursorRule.swift`：新增 `AppCursorRuleEngine.isTargetMissing(rule:availableEntryIDs:availablePackIDs:)`
- [x] 2.2 更新 `app/Sources/AppRulesSheet.swift`：检测规则目标失效并展示警示与一键“重绑到…”按钮（解决单选项 `Picker` 无法触发 `set:` 问题）

## 3. 测试、文档规范清理与验证归档

- [x] 3.1 更新 `spike/Tests/AuraCursorCoreTests/AppCursorRuleTests.swift`：补充 `isTargetMissing` 单元测试
- [x] 3.2 补齐 `openspec/specs/beta-hardening/spec.md` 与 `openspec/specs/vector-multiscale-rendering/spec.md` 的 `Purpose` 描述
- [x] 3.3 运行 `swift test --disable-sandbox`、`xcodebuild`（Debug + Release）及 `openspec validate --specs`，同步主 Spec、归档并提交 Git
