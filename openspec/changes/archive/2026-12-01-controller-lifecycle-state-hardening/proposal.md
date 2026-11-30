## Why

综合代码审查发现控制器与生命周期层存在多项 P0/P1 状态一致性与恢复边界缺陷：
1. `restoreOriginalCursorScaleIfNeeded` 忽略底层还原返回值，失败时仍清空 `originalSystemCursorScale`；`setCursorScale` 缺少 CGS 门禁且失败时污染原始缩放、未标记 `cleanExit = false`。
2. `exitActiveAppRuleOverride` 在 CGS 降级期间会提前清空 `activeAppRule` 后直接返回，导致基线无法恢复；`enterAppRuleOverride` 切向目标失效规则时未退出旧规则，且 `.applyEntry`/`.applyPack` 未校验 `!cursor.needsCalibration`；退出规则时失效基线条目未清除对应临时覆盖且可能漏刷光标。
3. `SystemLifecycleObserver` 外观 KVO 若在启动早期遇 `NSApp == nil` 永不重试；KVO 回调跨线程读 `effectiveAppearance`、无序派发 `Task`，且提前写 `lastObservedIsDark` 导致防抖抖动误触发。
4. `applySavedScheme` 在 `.fallbackToSystem` 覆盖态下会残留幽灵 `baselineEntriesByRole`，部分/全部条目失效时混拼新旧角色并误报成功；`saveCurrentAppliedAsScheme` 在规则覆盖态下会误保存临时覆盖；`setLeftHandedMode` 未取消在途 `retryWorkItem`。

## What Changes

- 加固 `SystemLifecycleObserver.swift`：补齐 `didFinishLaunchingNotification` KVO 安装兜底，改用 `DispatchQueue.main.async` 主线程 FIFO 读取最新外观并引入 `committedIsDark` 消除瞬态抖动误触发。
- 加固 `CursorController+Preferences.swift`：校验缩放设置/还原返回值与 CGS 门禁、修复覆盖态保存方案与切换方案时的幽灵基线/部分失效混拼/漏刷新，以及左撇子切换取消在途重试。
- 加固 `CursorController+AppRules.swift` 与 `CursorController.swift`：补齐规则覆盖校准门禁、失效目标切换自动退出旧规则、CGS 降级退出挂起 `pendingBaselineRestoreAfterHealthRecovery` 并在健康恢复时补执行，以及基线恢复失败时清除临时覆盖。

## Capabilities

### New Capabilities
- `controller-lifecycle-state-hardening`: 控制器多特性联动状态一致性、缩放安全恢复、应用规则降级恢复与外观 KVO 可靠防抖。

### Modified Capabilities
- 无

## Impact

- `app/Sources/SystemLifecycleObserver.swift`
- `app/Sources/CursorController.swift`
- `app/Sources/CursorController+AppRules.swift`
- `app/Sources/CursorController+Preferences.swift`
