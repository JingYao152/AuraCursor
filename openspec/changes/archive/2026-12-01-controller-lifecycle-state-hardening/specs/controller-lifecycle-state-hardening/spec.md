## Purpose

修复 AuraCursor 应用控制器与系统生命周期观察者在光标缩放还原、按前台应用规则切换/降级退出、命名方案切换与浅/深色外观 KVO 防抖之间的全部 P0/P1 状态一致性与竞态缺陷。

## ADDED Requirements

### Requirement: 光标缩放安全门禁与失败保留原始记录
`setCursorScale` MUST 在 `healthState.canApply` 为真且底层 `engine.setCursorScale` 成功后再记录 `originalSystemCursorScale` 并标记 `sessionState.cleanExit = false`；`restoreOriginalCursorScaleIfNeeded` MUST 仅在底层还原成功后才清空 `originalSystemCursorScale` 并落盘。

#### Scenario: 底层缩放还原失败时保留原始缩放记录以便重试
- **WHEN** `restoreOriginalCursorScaleIfNeeded` 调用 `engine.setCursorScale(original)` 返回 `false`
- **THEN** `sessionState.originalSystemCursorScale` 保持原值不被清空，且不会误报还原成功

### Requirement: 按前台应用规则校准门禁、防泄漏与 CGS 降级延迟基线恢复
`enterAppRuleOverride` MUST 先校验目标条目/指针包存在且已校准（`!cursor.needsCalibration`）；若目标失效且存在激活中的旧规则，MUST 退出旧规则以防光标泄漏。`exitActiveAppRuleOverride` 在 `!healthState.canApply` 时 MUST 记录待恢复标记并在 `runHealthCheck()` 恢复可用时自动补执行基线恢复；基线恢复中若单角色失效或注册失败，MUST 清除对应临时覆盖并在发生任意变更时刷新光标。

#### Scenario: 从有效规则切入目标失效规则时不泄漏旧规则光标
- **WHEN** 用户从命中有效规则 A 的应用切入命中规则 B（其目标条目已删除或未校准）的应用
- **THEN** 控制器退出规则 A 并恢复用户基线光标，不将规则 A 的临时光标泄漏到应用 B

### Requirement: 命名方案保存/切换与左撇子模式状态一致性
`saveCurrentAppliedAsScheme` 在 `hasActiveAppRuleOverride` 时 MUST 以 `baselineEntriesByRole` 为源保存；`applySavedScheme` MUST 按 `appliedEntryIDsByRole` 与 `baselineEntriesByRole` 的并集清理多余角色、对目标方案中失效或未校准角色还原原有自定义光标、在 `appliedCount == 0` 时上报错误并刷新光标；`setLeftHandedMode` MUST 取消在途 `retryWorkItem` 并递增 `applyGeneration`。

#### Scenario: 在系统回退覆盖态下切换命名方案不残留幽灵基线
- **WHEN** 用户在 `.fallbackToSystem` 规则覆盖期间切换至角色数更少的新命名方案
- **THEN** 不在新方案中的旧基线角色被同步清除出 `baselineEntriesByRole` 与 `sessionState`

### Requirement: 外观 KVO 必达安装与主线程 FIFO 防抖
`SystemLifecycleObserver` 在初始化时若 `NSApp == nil`，MUST 通过 `NSApplication.didFinishLaunchingNotification` 兜底安装外观 KVO；KVO 回调 MUST 通过 `DispatchQueue.main.async` 在主线程读取最新 `effectiveAppearance`，并仅在 0.3s 防抖真正触发回调时更新 `committedIsDark`，防止瞬态抖动误触发。

#### Scenario: 启动早期 NSApp 未就绪仍能可靠监听外观切换
- **WHEN** `SystemLifecycleObserver` 在 `NSApp` 尚未初始化完成时创建，随后应用完成启动并切换系统浅/深色模式
- **THEN** 外观 KVO 观察者已成功安装，且 0.3s 内 `Light → Dark → Light` 瞬态抖动不会误触发重应用
