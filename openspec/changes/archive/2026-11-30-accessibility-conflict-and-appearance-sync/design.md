## Context

Mousecape Issue #242 指出系统辅助功能自定义指针颜色会导致 CGS 光标仅在 Dock 生效。同时用户有调节系统光标缩放与跟随深浅色外观切换方案的高频诉求，但必须与既有的崩溃恢复、`per-app-cursor-rules` 临时覆盖和“零 TCC”原则严格兼容。

## Goals / Non-Goals

**Goals:**
- 使用 `CFPreferencesAppSynchronize("com.apple.universalaccess")` + `CFPreferencesCopyAppValue` 避免进程内 `UserDefaults` 缓存滞后，支持字典注入单测。
- 持久化 `originalSystemCursorScale: Float?` 到 `CursorSessionState`，保证退出/重置/崩溃时无损还原用户原有辅助功能缩放。
- `NSApp.effectiveAppearance` KVO 延迟至 `NSApp` 就绪后注册，使用 `bestMatch(from: [.darkAqua, .aqua]) == .darkAqua`、0.3s 防抖与 `lastObservedIsDark` 去重，在 `deinit` 中显式 `invalidate()`。
- 外观切换独立封装更新逻辑（绝不直接调用会清空 `activeAppRule` 的 `applySavedScheme`），并在 `exitActiveAppRuleOverride` 中补全 `needsCalibration` 校验。

**Non-Goals:**
- 不直接修改用户的 `com.apple.universalaccess` 系统偏好文件。
- 缩放倍率作为当前会话级调节，不强制跨重启覆盖系统辅助功能设置（避免与系统设置冲突）。

## Decisions

- **颜色偏离判定**：校验 `red/green/blue/alpha` 均为有限数；默认填充色 `(0, 0, 0, 1)`，默认轮廓色 `(1, 1, 1, 1)`，任意分量绝对差 > 0.05 即判定冲突。
- **系统设置深链降级**：优先打开 `x-apple.systempreferences:com.apple.preference.universalaccess?Seeing_Display`，若 `NSWorkspace.shared.open` 返回 `false` 则降级打开 `x-apple.systempreferences:com.apple.preference.universalaccess`。
- **静默抑制规则**：当 `crashRecoveryNotice != nil` 或 `appliedEntryIDsByRole.isEmpty && baselineEntriesByRole.isEmpty` 时，外观切换不静默启用自定义光标；启动恢复时若开启外观联动且存在绑定方案，直接采用当前外观对应方案，避免启动双重注册闪烁。
