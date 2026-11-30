## Context

AuraCursor 坚持零 TCC 权限（无需辅助功能 / 输入监控）与零第三方依赖原则。macOS AppKit 的 `NSWorkspace.didActivateApplicationNotification` 公开通知即可获取前台激活应用的 `bundleIdentifier` 与 `localizedName`，完全不需要任何隐私授权弹窗。

## Goals / Non-Goals

**Goals:**
- 零 TCC 权限监听前台应用切换，支持 150ms 防抖避免快速 `Cmd-Tab` 抖动。
- 将用户手动应用的“基准光标映射（`baselineEntriesByRole`）”与前台应用规则触发的“临时覆盖状态（`activeAppRule`）”解耦，确保临时回退不破坏用户会话记录、重启后仍可按基准恢复。
- 提供直观的 `AppRulesSheet` 规则管理弹窗（运行中应用快捷添加、`.app` 文件选择、远程桌面/虚拟机/设计软件一键预设）。

**Non-Goals:**
- 不基于窗口标题或网页 URL 匹配（那会需要辅助功能或浏览器扩展权限，违背零 TCC 红线）。
- 不做按单个显示器独立规则。

## Decisions

### 1. 基准状态与临时覆盖状态模型
- 在 `CursorController` 中维护：
  - `baselineEntriesByRole: [CursorRole: UUID]`：用户的持久基准自定义光标（与 `session.json` 同步）。
  - `appliedEntryIDsByRole: [CursorRole: UUID]`：当前实际注册到 CGS 的光标映射。
  - `activeAppRule: AppCursorRule?`：当前生效的前台应用规则（`nil` 表示处于正常基准态）。
- **进入 `.fallbackToSystem` 规则**：若当前有实际应用的光标，通过 `restoreAllSystemCursorsSafely(clearPersistentSnapshot: true)` 临时还原系统默认，清空 `appliedEntryIDsByRole` 与 `appliedExpectationsByRole`，但**保留 `baselineEntriesByRole` 与 `sessionState`**；设置 `activeAppRule = rule`。
- **进入 `.applyEntry` / `.applyPack` 规则**：先清理与新目标不重叠的已应用角色，再注册目标光标（不改写 `baselineEntriesByRole` 与 `sessionState`）；设置 `activeAppRule = rule`。
- **离开规则（或关闭规则总开关）**：先恢复当前临时注册的差异角色，再按 `baselineEntriesByRole` 重新注册用户的基准光标并刷新一次；清空 `activeAppRule`。
- **AuraCursor 自身激活**：当 `frontmostBundleID == Bundle.main.bundleIdentifier` 时直接忽略，避免用户切回 AuraCursor 查看或编辑规则时把正在生效的规则状态打断。

### 2. 零 TCC 监听与防抖
- 在 `SystemLifecycleObserver` 中注册 `NSWorkspace.shared.notificationCenter` 的 `NSWorkspace.didActivateApplicationNotification`，防抖 0.15s 后将 `(bundleIdentifier, localizedName)` 回调给 `CursorController`。

### 3. 诊断隐私
- 诊断日志仅记录事件类型与规则动作（`fallbackToSystem` / `applyEntry` / `applyPack` / `restoreBaseline`），不记录敏感文件路径或用户输入。

## Risks / Trade-offs

- **规则目标条目被用户从光标库删除**：切入时若找不到目标条目，安全降级为保持当前状态或回退系统默认，并记录脱敏日志，绝不崩溃或留下空白光标。
- **用户在临时覆盖态下手动点击“应用”或“恢复”**：视为用户显式接管，立即解除 `activeAppRule` 并以用户新操作更新 `baselineEntriesByRole`。
