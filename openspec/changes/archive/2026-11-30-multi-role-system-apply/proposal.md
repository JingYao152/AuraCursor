## Why

Public Beta 版本仅支持将 Windows 指针包中的 3 个核心角色（箭头、文本、手型）应用为 macOS 系统光标，其余 14 个角色（等待、后台运行、帮助、十字、不可用、垂直/水平/对角线调整、移动等）只能入库预览而无法应用，导致用户导入完整指针包后体验割裂。扩展至全部可映射的 macOS 系统光标角色，是 `docs/mvp-prioritization.md` 中 v1.1 排序第一的高价值能力。

## What Changes

- 将 `CursorRole` 的系统级应用能力从核心 3 角色扩展至全部 13 个具备原生 macOS CGS 光标键的角色（箭头、文本、手型 + 等待、后台运行、帮助、精确选择、不可用、垂直/水平/双对角线调整、移动），并集中定义每个角色的 CGS 键名与 macOS 26+ `S` 变体映射。
- 其余 4 个 macOS 无原生对应系统键的 Windows 专属角色（手写、候选选择、位置选择、人员选择）保持入库、预览与校准能力，明确标注“macOS 无对应系统光标”。
- 引擎健康探测与增量原始快照覆盖全部 13 个可应用角色，单角色不可读时隔离降级，不阻断其余可用角色。
- 整包一键应用升级为“应用本包可应用角色”，支持一次应用整包内全部可用角色（含越界热点确认策略与结果汇总）；状态胶囊与菜单栏在应用超过 3 个角色时自动紧凑汇总，支持单角色恢复与一键恢复全部。

## Capabilities

### New Capabilities
- `multi-role-system-apply`: 将 Windows 指针包中全部 13 个可映射角色应用到 macOS 系统级 CGS 光标，支持逐角色探测、增量快照隔离、整包一键应用与紧凑状态管理。

### Modified Capabilities
- 无（保持既有 `beta-core-roles` 能力完全向后兼容，增量扩展至多角色应用）。

## Impact

- `spike/Sources/AuraCursorCore/CursorRole.swift`: 新增 `CGSKeySpec`、13 角色 `systemApplicableRoles` 及完整应用/恢复文案。
- `spike/Sources/AuraSpike/CursorEngine.swift`: 更新默认键名列表与多键快照/恢复支持。
- `app/Sources/CursorSessionStore.swift`: `resolvedEntriesByRole` 扩展至全部 13 个可应用角色，保持旧版 `session.json` 兼容。
- `app/Sources/CursorController.swift` & `CursorController+Diagnostics.swift`: 逐角色健康探测、单角色与整包多角色应用/恢复、生命周期漂移重应用与诊断导出覆盖全部 13 角色。
- `app/Sources/ContentView.swift` & `MenuBarView.swift`: 更新可应用角标、整包一键应用按钮及多角色紧凑状态展示。
- `spike/Tests/AuraCursorCoreTests/CursorRoleMappingTests.swift`: 新增多角色 CGS 映射与完整性单元测试。
