## Purpose

在不申请任何辅助功能或输入监控 TCC 权限的前提下，通过 macOS Carbon `RegisterEventHotKey` 提供用户可自定义的全局紧急恢复系统光标（默认 `⌘⌥⇧R`）与方案循环切换（默认 `⌘⌥⇧S`）快捷键，并支持用户在偏好中随时启停与改键。

## Requirements

### Requirement: 零 TCC 全局热键注册与安全清理
`GlobalHotkeyManager` MUST 仅使用 macOS 原生 `Carbon.HIToolbox` 的 `RegisterEventHotKey` / `InstallEventHandler` 注册用户配置的紧急恢复与循环切换方案全局热键（默认分别为 `⌘⌥⇧R` 与 `⌘⌥⇧S`，支持自定义动态重注册与录制态暂停），不得请求任何 TCC 权限；关闭、暂停或释放时 MUST 反注册全部热键并在释放时移除事件处理器，不得泄漏。

#### Scenario: 用户开启或关闭全局热键开关时按当前绑定即时生效与注销
- **WHEN** 用户切换全局热键总开关
- **THEN** 开启时按当前持久化绑定（默认 `⌘⌥⇧R` / `⌘⌥⇧S`）注册两条热键并在任意前台应用触发主线程回调，关闭时立即反注册并持久化 `globalHotkeysEnabled == false`

### Requirement: 偏好向后兼容与方案循环切换
`AuraPreferences.globalHotkeysEnabled` MUST 默认为 `true`，`emergencyRestoreHotkey` 与 `cycleSchemeHotkey` MUST 默认为 `⌘⌥⇧R` 与 `⌘⌥⇧S`，且在解码缺少这些字段的旧版 `preferences.json` 时向后兼容回退为默认值；按下当前绑定的循环切换方案热键触发 `cycleToNextSavedScheme()` 时，若存在已保存方案 MUST 按序循环切换至下一套方案，若无方案则给出温和提示且不破坏当前光标。

#### Scenario: 旧版偏好 JSON 解码自动启用全局热键与默认组合
- **WHEN** `JSONDecoder` 解码不含 `globalHotkeysEnabled`、`emergencyRestoreHotkey` 与 `cycleSchemeHotkey` 字段的历史 `preferences.json`
- **THEN** 解码成功且 `globalHotkeysEnabled == true`、`emergencyRestoreHotkey == .defaultEmergencyRestore`、`cycleSchemeHotkey == .defaultCycleScheme`
