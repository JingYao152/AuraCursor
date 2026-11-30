## Context

AuraCursor 在 `beta-core-roles` 中已建立按 `CursorRole` 隔离的 CGS 键名探测、增量原始快照、会话持久化与单角色/整包应用链路，但当时仅对 `.arrow`、`.ibeam`、`.hand` 三个核心角色开放。实机探测 macOS 15.8.1 CoreGraphics 与 HIServices 光标表后，确认共有 13 个 Windows 角色具备直接对应的 macOS CGS 系统键。

## Goals / Non-Goals

**Goals:**
- 在 `CursorRole` 中统一声明 13 个可应用角色的 CGS 键名映射（`CGSKeySpec`）与中文操作文案，消除 UI/Controller 中的硬编码键名。
- 复用既有 `CursorEngine` 增量快照、回读校验与 Dock 覆盖逻辑，零新增第三方依赖、零 TCC 权限。
- 保证旧版 `session.json` 与 `library.json` 100% 向后兼容。

**Non-Goals:**
- 不为 macOS 无原生系统光标键的 4 个 Windows 角色（`handwriting`、`upArrow`、`pin`、`person`）伪造或覆盖其他无关系统键。
- 不在本变更中实现按前台应用自动切换（留待 `per-app-cursor-rules`）。

## Decisions

### 1. 13 角色 CGS 键名映射表（已在 macOS 15.8.1 实机回读验证）
- `.arrow` → `com.apple.coregraphics.Arrow`（macOS 26+ 优先探测 `ArrowS`）
- `.ibeam` → `com.apple.coregraphics.IBeam`（macOS 26+ 优先探测 `IBeamS`）
- `.hand` → `com.apple.cursor.13`（PointingHand）
- `.wait` → `com.apple.coregraphics.Wait`（30 帧等待光标）
- `.appStarting` → `com.apple.cursor.4`（BusyButClickable）
- `.help` → `com.apple.cursor.40`（Help）
- `.cross` → `com.apple.cursor.20`（Cross）
- `.no` → `com.apple.cursor.3`（NotAllowed）
- `.sizeNS` → `com.apple.cursor.32`（ResizeNorthSouth）
- `.sizeWE` → `com.apple.cursor.28`（ResizeEastWest）
- `.sizeNWSE` → `com.apple.cursor.34`（ResizeNorthwestSoutheast）
- `.sizeNESW` → `com.apple.cursor.30`（ResizeNortheastSouthwest）
- `.sizeAll` → `com.apple.cursor.39`（Move）

### 2. 向后兼容 API 设计
- 新增 `CursorRole.systemApplicableRoles`（13 个角色）与 `isSystemApplicable`。
- 保留 `coreApplicableRoles`（3 个核心角色）和 `isCoreApplicable`；将 `isApplicableInMVP` 转发至 `isSystemApplicable`，确保既有 `CursorLibrary` 升级逻辑与导入报告自动识别全部 13 个可应用角色。

### 3. 多角色状态展示
- 顶部状态胶囊在 `appliedRolesOrdered.count <= 3` 时展示角色短名（如 `箭头 · 文本 · 手型`），在 `> 3` 时展示 `已应用 N 个角色`，并在 `.help()` tooltip 中列出全部角色与文件名。
- 菜单栏在已应用角色较多时通过“按角色恢复”子菜单收纳逐角色恢复项，同时把“恢复全部系统光标”保持在一级菜单显眼位置。

## Risks / Trade-offs

- **不同 macOS 大版本 CGS 数字键可能变动**：通过启动时逐角色 `probeRoleKey` 只读探测 + 隔离降级缓解；单个键不可读不会影响其他角色。
- **整包批量注册耗时**：批量注册时将 `refreshImmediately` 设为 `false`，全部角色注册完成后仅调用一次 `engine.refreshCursor()`，确保总耗时仍在 1 秒内。
