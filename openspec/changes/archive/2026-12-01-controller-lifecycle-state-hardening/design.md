## Context

针对综合审查中发现的控制器与生命周期层 P0/P1 问题执行定向状态机加固，保持 0 第三方依赖与 0 TCC 权限不变。

## Decisions

1. **缩放安全还原**：`setCursorScale` 先校验 `healthState.canApply` 并缓存调用前倍率，仅在 `engine.setCursorScale(clamped)` 成功后写入 `originalSystemCursorScale` 与 `cleanExit = false`；`restoreOriginalCursorScaleIfNeeded` 仅在底层还原成功后再清空持久化记录。
2. **规则覆盖与延迟恢复**：在 `CursorController` 中增加 `pendingBaselineRestoreAfterHealthRecovery: Bool`。当 `!healthState.canApply` 时退出规则会置该标记为 `true`，待 `runHealthCheck()` 恢复可用且无活跃规则覆盖时自动补执行基线恢复。`enterAppRuleOverride` 在修改任何状态前先校验目标条目/包与 `!needsCalibration`，失效时若已有旧规则则立即退出恢复基线。
3. **方案切换与保存语义**：`saveCurrentAppliedAsScheme` 在 `hasActiveAppRuleOverride` 时取 `baselineEntriesByRole`；`applySavedScheme` 按 `appliedEntryIDsByRole` 与 `baselineEntriesByRole` 并集清理角色，并对目标方案中失效/未校准的角色执行单角色还原与清理。
4. **外观 KVO 主线程 FIFO 防抖**：`SystemLifecycleObserver` 增加 `didFinishLaunchingObserver` 兜底，KVO 闭包通过 `DispatchQueue.main.async` 排入主线程读取最新外观，使用 `committedIsDark` 仅在防抖真正触发时更新，彻底消除竞态与瞬态抖动误触发。
