## Purpose

将 AuraCursor 的零 TCC 全局热键从硬编码的 `⌘⌥⇧R` / `⌘⌥⇧S` 升级为用户可自定义的快捷键绑定，提供安全的本地快捷键录制器、合法性与冲突回滚保护以及向后兼容的偏好持久化。

## Requirements

### Requirement: 快捷键数据模型与合法性校验
`GlobalHotkeyShortcut` MUST 以 `keyCode: UInt32` 与归一化后的 `carbonModifiers: UInt32` 表示快捷键，使用显式集合识别非连续功能键（`F1`–`F19`）与受支持键码表，并提供稳定的可读格式化（`displayString`，刻意保持 `⌘⌥⇧⌃` 顺序，默认紧急恢复为 `⌘⌥⇧R`，默认循环切换方案为 `⌘⌥⇧S`）。合法性校验 MUST 拒绝纯修饰键、`Esc`、未映射按键、无 `⌘`/`⌥`/`⌃` 的非功能键、系统高危及单 `⌘` 常用编辑组合（`⌘Q`、`⌘W`、`⌘H`、`⌘M`、`⌘,`、`⌘Tab`、`⌘Space`、`⌘⌥Esc`、`⌘⌃Q`、`⌘C/V/X/A/Z/S`）以及两条动作间的重复绑定。

#### Scenario: 拒绝无修饰键、仅 Shift 或系统高危保留键
- **WHEN** 校验裸字母键 `R`、`⇧R`、`⌘C` 或 `⌘W`
- **THEN** 校验返回明确错误（缺少必要修饰键或系统保留组合），不会覆盖现有有效快捷键

#### Scenario: 允许无修饰键或带修饰键的离散功能键
- **WHEN** 校验 `F1`（`keyCode == 122`）或 `⌘F12`（`keyCode == 111`）
- **THEN** 校验通过且 `displayString` 分别输出 `F1` 与 `⌘F12`

#### Scenario: 拒绝两条动作绑定同一快捷键
- **WHEN** 用户尝试将“循环切换方案”修改为与“紧急恢复”相同的快捷键组合
- **THEN** 校验返回 `.duplicateBinding` 并阻止保存

### Requirement: 偏好持久化向后兼容与两阶段清洗
`AuraPreferences` MUST 持久化 `emergencyRestoreHotkey` 与 `cycleSchemeHotkey`，在解码缺少这两个字段的历史 `preferences.json` 时 MUST 自动回退至默认 `⌘⌥⇧R` 与 `⌘⌥⇧S`；若持久化 JSON 包含非法值或单条回退后形成交叉重复，MUST 执行两阶段清洗并安全回退至无冲突默认值。

#### Scenario: 旧版偏好文件无痛升级
- **WHEN** `JSONDecoder` 解码不含 `emergencyRestoreHotkey` / `cycleSchemeHotkey` 的历史 `preferences.json`
- **THEN** 解码成功且两条快捷键分别等于 `.defaultEmergencyRestore` 与 `.defaultCycleScheme`

#### Scenario: 损坏且交叉重复的偏好 JSON 自动清洗
- **WHEN** `preferences.json` 中 `emergencyRestoreHotkey` 为 `⌘⌥⇧S` 且 `cycleSchemeHotkey` 为非法单键 `R`
- **THEN** 解码不会产生双 `⌘⌥⇧S` 重复绑定，而是将两条同时安全回退至 `⌘⌥⇧R` 与 `⌘⌥⇧S`

### Requirement: 零 TCC 动态重注册、按动作隔离回滚与原子全部重置
`GlobalHotkeyManager` MUST 继续仅使用 macOS Carbon `RegisterEventHotKey` / `InstallEventHandler` 注册自定义快捷键，严禁申请辅助功能或输入监控 TCC 权限，且通过 `scripts/preflight-release.sh` 静态红线扫描。`enabled` 与 `suspended` MUST 正交（仅 `enabled && !suspended` 时注册生效），`InstallEventHandler` MUST 防重入。单条修改 MUST 仅重注册变更动作；若新键被系统占用则自动回滚原绑定（若回滚亦失败则如实标记该动作未注册）；「全部恢复默认」MUST 原子更新双条绑定。

#### Scenario: 新快捷键被系统占用时回滚原绑定且不干扰另一条热键
- **WHEN** 用户修改“循环切换方案”快捷键且 `RegisterEventHotKey` 返回占用冲突
- **THEN** 紧急恢复热键保持不受影响，循环切换方案自动恢复注册原快捷键，`preferences.json` 不被破坏并展示冲突提示

#### Scenario: 交叉绑定下执行全部恢复默认原子成功
- **WHEN** 用户曾将“紧急恢复”绑定为 `⌘⌥⇧S`、“循环切换方案”绑定为 `⌘⌥⇧K`，随后点击“全部恢复默认”
- **THEN** 一次性原子恢复为 `⌘⌥⇧R` 与 `⌘⌥⇧S`，不会因中间态重复绑定而失败

### Requirement: 原生零 TCC 快捷键录制器与动态 UI 展示
应用 MUST 提供 `GlobalHotkeysSheet`（仅在录制态注册 `NSEvent.addLocalMonitorForEvents` 监听 `.keyDown` 与 `.flagsChanged`），录制态捕获的 `.keyDown`（含 `Esc` 取消与 `Return`）MUST 吞噬事件（返回 `nil`）且禁用完成按钮默认回车，防止误关弹窗；在捕获完成、`Esc` 取消、切行、关总开关、`onDisappear` 或窗口/应用失焦时 MUST 统一清理 monitor 并恢复 `setSuspended(false)`。主窗口工具栏菜单、菜单栏弹窗与触发提示文案 MUST 动态显示当前快捷键，并在弹窗内如实呈现每条热键的注册状态。

#### Scenario: 录制态按 Esc 或切走窗口焦点不误关弹窗且无状态泄漏
- **WHEN** 用户在 `GlobalHotkeysSheet` 进入录制态后按下 `Esc` 或切换至其他应用
- **THEN** 仅退出录制态而不关闭设置弹窗，局部事件监听器被移除，且 `GlobalHotkeyManager` 恢复为非暂停状态

#### Scenario: 自定义快捷键后全界面文案同步更新
- **WHEN** 用户将紧急恢复快捷键修改为 `⌘⌥K`
- **THEN** 主窗口工具栏菜单、菜单栏开关标签及触发后的状态提示均实时显示 `⌘⌥K`
