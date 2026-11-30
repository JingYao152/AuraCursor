## Why

代码审查发现两个 P1 特性的边界状态与交互仍有以下隐患：
1. 在按应用规则临时覆盖期间删除库中条目或单角色应用失败回退时，`baselineEntriesByRole` 与 `sessionState` 未同步清理，可能导致离开规则应用后尝试恢复已删除或已失败的条目。
2. 当规则指向的目标光标或指针包被从库中删除且仅剩唯一可选项时，`AppRulesSheet` 的 `Picker` 无法触发 `set:` 写回，规则仍保留已失效的 UUID。
3. 在 `fallbackToSystem` 规则生效期间，菜单栏“恢复系统光标”按钮被禁用，用户无法在当前应用内直接取消离开后的自动恢复。
4. `applyPackCoreRoles()` 报错仍残留“核心角色”旧文案，且两个既有主 Spec 的 `Purpose` 仍为 `TBD` 占位符。

## What Changes

- 将上述边界状态一致性、失效目标兜底提示/一键重绑、临时回退期间的取消基准入口及文案统一纳入 `per-app-cursor-rules` 与 `multi-role-system-apply` 规格并完成代码修复。
- 补充 `AppCursorRule` 目标有效性校验逻辑与单元测试，并补齐 `beta-hardening` 与 `vector-multiscale-rendering` 主 Spec 的 `Purpose` 描述，消除 `openspec validate --specs` 警告。

## Capabilities

### New Capabilities
- 无

### Modified Capabilities
- `per-app-cursor-rules`: 补充删除条目/应用失败时的 `baselineEntriesByRole` 同步清理、规则目标失效时的显式提示与重绑能力，以及临时回退期间从菜单栏清空基准光标的入口。
- `multi-role-system-apply`: 统一整包多角色应用失败提示文案为“角色文件”，不再残留“核心角色”旧表述。

## Impact

- `spike/Sources/AuraCursorCore/AppCursorRule.swift` & `spike/Tests/AuraCursorCoreTests/AppCursorRuleTests.swift`
- `app/Sources/CursorController.swift`、`app/Sources/AppRulesSheet.swift`、`app/Sources/MenuBarView.swift`
- `openspec/specs/beta-hardening/spec.md`、`openspec/specs/vector-multiscale-rendering/spec.md`
