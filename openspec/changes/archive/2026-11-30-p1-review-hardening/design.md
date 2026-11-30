## Context

基于对 `multi-role-system-apply` 与 `per-app-cursor-rules` 的代码审查，补齐状态机与 UI 边界的最后几处一致性细节。

## Goals / Non-Goals

**Goals:**
- 保证 `baselineEntriesByRole` 在条目删除、应用失败回退、菜单栏取消基准时与 `sessionState` 严格一致。
- 解决 `AppRulesSheet` 中规则目标被删除后在单选项 `Picker` 下无法触发 `set:` 的问题。
- 消除 `openspec validate --specs` 的 `TBD` Purpose 警告。

**Non-Goals:**
- 不改变既有 CGS 底层注册协议与持久化文件格式。

## Decisions

- 在 `AppCursorRuleEngine` 增加 `isTargetMissing(rule:availableEntryIDs:availablePackIDs:)` 纯函数，供 UI 与单元测试复用。
- 在 `MenuBarView` 中，当 `appliedRolesOrdered.isEmpty` 但 `activeAppRule != nil && !controller.baselineEntriesByRole.isEmpty` 时，提供“取消离开后自动恢复”按钮，调用 `controller.restore()` 彻底清空基准。
