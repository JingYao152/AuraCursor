# accessibility-conflict-and-appearance-sync Specification

## Purpose
解决 macOS 实机高频痛点：提供零 TCC 的辅助功能指针颜色冲突实时只读检测与系统设置直达引导、支持无损还原原始倍率的系统光标缩放快捷调节，以及与按应用规则/崩溃恢复严格隔离的浅/深色外观自动切换方案。

## Requirements

### Requirement: 辅助功能指针颜色冲突实时只读检测与引导
系统 MUST 在健康检查与窗口激活（`onAppDidBecomeActive`）时通过 `CFPreferences` 只读同步检测 `com.apple.universalaccess` 的 `cursorFill` / `cursorOutline`（含 `r/g/b` 与 `alpha` 偏离判定，不修改系统设置、零 TCC）；若检测到非默认自定义配色，MUST 展示非阻断排障提示并提供系统设置直达按钮（深链失败时自动降级打开辅助功能主面板）。

#### Scenario: 检测到自定义颜色并在用户还原切回窗口后自动消除提示
- **WHEN** 检测到 `cursorFill` 或 `cursorOutline` 偏离默认黑填白边（含半透明 `alpha < 0.95`）
- **THEN** 主窗口展示排障提示并提供“打开辅助功能设置”按钮；用户在系统设置还原颜色并切回 AuraCursor 窗口时，重新检测通过后提示自动消失

#### Scenario: 系统指针为默认配色时不产生误报
- **WHEN** `com.apple.universalaccess` 未配置自定义指针填充/轮廓色或配置为默认黑填白边（`alpha == 1.0`）
- **THEN** 检测器返回无冲突，主窗口不显示冲突警告横幅

### Requirement: 可还原原始倍率的系统光标缩放安全调节
应用 MUST 提供 `[1.0, 3.0]` 范围内的系统光标缩放倍率读取与快捷调节，并在首次由 AuraCursor 修改缩放前将系统原始缩放值持久化到 `session.json`；退出应用（`restoreForTermination`）、重置（`resetAndRemoveAll`）或崩溃启动恢复时，MUST 仅在曾由 AuraCursor 修改过缩放的情况下将其还原为原始系统缩放值。

#### Scenario: 调整光标缩放并在退出或重置时还原原始系统缩放
- **WHEN** 系统原缩放为 `1.25×`，用户在 AuraCursor 中将其调整为 `2.0×` 后正常退出或点击“恢复并移除”
- **THEN** 应用将系统光标缩放无损还原为 `1.25×`（而非硬编码破坏为 `1.0×`），并清除 `originalSystemCursorScale` 记录

### Requirement: 与覆盖态和崩溃恢复隔离的浅/深色外观自动切换
应用 MUST 支持绑定浅色与深色 `SavedCursorScheme` 并开启外观联动（删除方案时同步清理悬挂绑定），在 `NSApp` 就绪后通过防抖 KVO 监听 `effectiveAppearance`；外观切换 MUST 遵守状态机隔离：崩溃恢复未确认期间及用户已主动恢复为全系统默认时保持静默，处于 `activeAppRule` 临时覆盖态时仅以有效已校准条目更新 `baselineEntriesByRole` 与 `sessionState` 而不打断当前临时覆盖。

#### Scenario: 系统切入深色模式时自动切换深色方案
- **WHEN** 用户已应用自定义光标、开启外观联动并绑定浅色方案 A 与深色方案 B，macOS 切换为深色外观且当前未处于按应用规则覆盖态
- **THEN** 应用自动切换并应用深色方案 B，同步更新 `baselineEntriesByRole` 与 `sessionState`

#### Scenario: 处于按应用规则临时回退期间外观切换不破坏临时回退
- **WHEN** 当前前台应用为 Figma 并已触发 `fallbackToSystem` 临时回退，此时系统切入深色模式
- **THEN** 系统光标保持默认回退状态不闪烁，且基准状态更新为深色方案 B 中的已校准条目；离开 Figma 后自动恢复为深色方案 B
