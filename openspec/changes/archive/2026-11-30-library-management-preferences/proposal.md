## Why

随着用户导入多个 Windows 指针包或 `.cape` 方案，侧边栏扁平列表难以及时定位某个包内的所有角色、筛选需校准条目，也无法在混搭多套光标后一键保存与切换方案；同时 `docs/PRD.md`（Q12）与 `docs/mvp-prioritization.md` 将“拖入即应用”可选偏好、多套方案切换与光标库分组管理列为 v1.1 的 P2 重点能力。

## What Changes

- 新增纯 Swift 偏好与方案持久化核心（`UserPreferences.swift`）：
  - `AuraPreferences`：持久化 `autoApplyOnDrop`（默认 `false`）、`libraryViewMode`（全部列表 / 按指针包分组）与 `libraryFilter`（全部 / 可应用 / 需校准）。
  - `SavedCursorScheme` 与 `SavedSchemeStore`：支持将当前已应用的多角色光标组合保存为命名方案、重命名、删除及一键切换应用。
- 在 `CursorController` 中集成偏好读写、拖入后自动应用安全护栏（仅在引擎可用且热点未越界时自动应用，越界项自动跳过并提示先校准）以及已保存方案的一键切换/增量替换。
- 在 `ContentView` 与 `MenuBarView` 中升级侧边栏分组与筛选栏，新增工具栏“方案”菜单（保存当前方案、一键切换、删除）与“生命周期与安全”菜单中的“拖入后自动应用”快捷偏好开关。

## Capabilities

### New Capabilities
- `library-management-preferences`: 光标库按指针包分组与筛选、命名光标方案保存与一键切换，以及“拖入后自动应用”等快捷偏好设置。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/UserPreferences.swift`（新增）
- `spike/Tests/AuraCursorCoreTests/PreferencesAndSchemesTests.swift`（新增）
- `app/project.yml`、`app/Sources/CursorController+Preferences.swift`（新增）、`app/Sources/CursorController.swift`、`app/Sources/ContentView.swift`、`app/Sources/MenuBarView.swift`
