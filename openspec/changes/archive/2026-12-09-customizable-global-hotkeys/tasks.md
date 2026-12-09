# Tasks: 自定义全局快捷键（Customizable Global Hotkeys）

## 1. 核心数据模型与两阶段清洗持久化（`AuraCursorCore`）
- [x] 在 `spike/Sources/AuraCursorCore/UserPreferences.swift` 中新增 `GlobalHotkeyAction`、`GlobalHotkeyValidationError`、`GlobalHotkeyShortcut`（显式非连续功能键 `Set<UInt32>`、受支持键码映射表、修饰键掩码归一化、刻意保持 `⌘⌥⇧⌃` 顺序的 `displayString`、完整合法性与系统高危/常用编辑键校验）。
- [x] 扩展 `AuraPreferences` 新增 `emergencyRestoreHotkey` 与 `cycleSchemeHotkey`，在 `init(from:)` 中实现历史 JSON 向后兼容与两阶段安全清洗（含单条非法回退后交叉重复的双条重置）。

## 2. 零 TCC 动态热键管理与控制器状态闭环（`App`）
- [x] 升级 `app/Sources/GlobalHotkeyManager.swift`：实现 `isEnabled && !isSuspended` 正交状态机、单次 `InstallEventHandler` 防重入、按动作细粒度注销/重注册（不干扰另一条热键）以及逐条冲突结果返回。
- [x] 在 `app/Sources/CursorController.swift` 与 `app/Sources/CursorController+Preferences.swift` 中维护实时 `hotkeyRegistrationResult`，新增 `isShowingGlobalHotkeys`、`updateGlobalHotkey(_:for:)`（含失败回滚与回滚二次失败诚实上报）、`resetGlobalHotkey(for:)`、原子 `resetAllGlobalHotkeys()` 与 `setGlobalHotkeysSuspended(_:)`；动态化触发提示文案。

## 3. 原生零 TCC 快捷键录制器弹窗与入口（`App`）
- [x] 新建 `app/Sources/GlobalHotkeysSheet.swift`（遵循 `AuraDesignTokens` / `GlassSurface` 风格），实现基于 `NSEvent.addLocalMonitorForEvents`（`.keyDown` + `.flagsChanged` 修饰键实时预览）的录制按钮：吞噬 `.keyDown` 返回 `nil`、忽略 `isARepeat`、录制态禁用完成按钮 `.defaultAction`、统一 `stopRecording()` 在捕获/`Esc`/切行/关总开关/`onDisappear`/应用与窗口失焦时无条件清理 monitor 并恢复 `setSuspended(false)`；展示每条热键的实时注册状态与单条/全部恢复默认。
- [x] 更新 `app/Sources/ContentView.swift` 与 `app/Sources/MenuBarView.swift`，将全局热键开关标签改为动态显示当前快捷键，并接入“自定义全局热键…”弹窗入口。
- [x] 核查新增 Swift 源码字符串与注释，确保不含 `preflight-release.sh` 静态扫描的 `TCC_API_PATTERN` 关键词。

## 4. 自动化测试与验证门槛
- [x] 在 `spike/Tests/AuraCursorCoreTests/PreferencesAndSchemesTests.swift` 补充单测：默认格式化（`⌘⌥⇧R`/`⌘⌥⇧S`）、离散功能键（`F1`/`F12`/`F19`）、非法键（裸键/仅 Shift/纯修饰键/`Esc`/未映射键/系统高危与单 `⌘` 编辑键/重复键）、修饰键额外标志位归一化、旧版偏好 JSON 兼容解码与交叉损坏 JSON 两阶段清洗。
- [x] 在隔离 worktree 内运行 `cd spike && swift test --disable-sandbox`、`cd app && xcodegen generate && xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build` 及 `./scripts/preflight-release.sh --quick --skip-tests`（验证零网络/零 TCC 静态红线），确认全部通过。
