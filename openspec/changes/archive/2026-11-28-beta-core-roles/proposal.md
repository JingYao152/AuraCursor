## Why

AuraCursor 已完成 MVP 全部 4 种输入形态（`.cur`、`.ani`、含 `Install.inf` 文件夹与 `.zip` 压缩包）、热点校准及 CGS 生命周期闭环，但目前系统级应用仍仅限于单一的 `Normal Select`（系统箭头）角色。用户导入一套完整 Windows 指针包后，在输入文本（I 型）或悬停链接（手型）时仍会跳回系统默认光标，割裂感明显。

依据 `docs/PRD.md`（Q4 已定稿决策）与 `docs/mvp-prioritization.md`，“公开 Beta 前将系统级应用扩展至 **箭头（Arrow）/ 文本（IBeam）/ 手型（Hand）** 三个核心角色，其余角色保留入库试玩与校准（留待 v1.1）”。本变更将 CGS 引擎、会话状态、生命周期守卫与工作台交互从单键 Arrow 升级为可安全隔离、逐键快照、一键恢复的三角色核心架构。

## What Changes

- **扩展 `CursorRole` 核心应用边界（`AuraCursorCore`）**：
  - 将 `arrow`（常规选择）、`ibeam`（文本选择）、`hand`（链接选择/手型）定义为公开 Beta 核心可应用角色（`isCoreApplicableRole`），其余 14 个角色保持入库、试玩与校准但标注“已保存，v1.1 支持应用”。
- **升级 `CursorEngine` 支持多角色 CGS 键名探测、逐键快照与恢复**：
  - 建立核心角色到 macOS CGS 键名的隔离映射：`arrow` → `com.apple.coregraphics.Arrow`（macOS 26+ 探测 `ArrowS`）、`ibeam` → `com.apple.coregraphics.IBeam`（macOS 26+ 探测 `IBeamS`）、`hand` → `com.apple.cursor.13`（PointingHand）。
  - 启动健康检查改为逐角色探测可读性（单角色不可读时仅降级该角色并提示，不阻断其他可用核心角色）。
  - 持久化快照 `SnapshotManifest` 支持增量按需补充新键（绝不覆盖已存在的系统原始键快照），支持按单角色恢复及一次性恢复全部已修改键。
- **向后兼容升级 `CursorSessionStore` 与生命周期守卫（`CursorController`）**：
  - 在 `CursorSessionState` 中新增 `appliedEntriesByRole: [String: UUID]`（向后兼容旧版 `lastAppliedEntryID` 平滑迁移）。
  - 睡眠唤醒、显示器热插拔、正常退出、重启自动恢复、崩溃/强退兜底与“恢复并移除”全面覆盖全部已应用的核心角色；任一角色注册失败时只回滚该角色，不破坏其他已应用角色。
- **工作台与菜单栏支持单角色应用、整包核心角色一键应用与分角色恢复**：
  - 选中文本或手型条目时，底部操作栏按钮文案自动适配为“应用到系统文本光标” / “应用到系统手型光标”，并在已应用时支持单独恢复该角色。
  - 选中属于指针包（含多个核心角色）的条目时，提供“一键应用本包核心角色”入口（自动跳过热点越界未校准项并汇总提示）。
  - 顶部状态胶囊、左侧边栏徽标与菜单栏菜单同步展示当前已应用的角色数量/明细，并提供“恢复全部系统光标”。

## Capabilities

### New Capabilities
- `beta-core-roles`: 公开 Beta 核心三角色（箭头 / 文本 / 手型）的 CGS 键名探测映射、逐键原始快照保护、多角色并行应用与恢复、整包核心角色一键应用及向后兼容的多角色会话持久化。

### Modified Capabilities
- `cgs-lifecycle-resilience`: 将常驻菜单栏恢复、原始快照持久化、崩溃兜底、登录后自动恢复及休眠唤醒/热插拔校验从单一 Arrow 扩展至核心三角色集合。
- `desktop-glass-shell`: 更新系统光标应用/恢复状态展示与非核心角色边界提示，开放文本与手型角色的系统级应用、增加整包核心角色一键应用及分角色状态徽标。

## Impact

- **受影响代码**：
  - `spike/Sources/AuraCursorCore/CursorRole.swift`：新增 `isCoreApplicableRole` / `coreApplicableRoles` 与角色动词/目标显示文案（保持 `isApplicableInMVP` 兼容别名或平滑切换）；更新 `InfFolderPackTests` / 新增角色映射单元测试。
  - `spike/Sources/AuraSpike/CursorEngine.swift`：支持多键健康探测、增量合并 `SnapshotManifest`（不覆盖已有原始键）、按角色键应用/回读/恢复与多键回退清理。
  - `app/Sources/CursorSessionStore.swift`：向后兼容扩展 `appliedEntriesByRole` 字段。
  - `app/Sources/CursorController.swift`：将 `appliedItemID` 升级为 `appliedEntryIDsByRole: [CursorRole: UUID]`，支持单角色应用/恢复、整包核心角色一键应用、多角色唤醒/崩溃/退出恢复。
  - `app/Sources/ContentView.swift`、`app/Sources/MenuBarView.swift`、`app/Sources/CursorLibrary.swift`：更新操作栏文案、边栏分角色“已应用”徽标、菜单栏多角色列表与“恢复全部系统光标”入口。
- **非目标边界**：暂不应用等待（Wait）、缩放、十字、禁止等其余 14 个角色（留待 v1.1）；不做按前台应用切换；不新增任何 TCC 权限。
