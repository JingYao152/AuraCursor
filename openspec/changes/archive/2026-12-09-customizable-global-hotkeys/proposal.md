# Proposal: 自定义全局快捷键（Customizable Global Hotkeys）

## Background
当前 AuraCursor 已通过零 TCC 权限的 macOS Carbon `RegisterEventHotKey` 提供两条全局快捷键：紧急恢复系统默认光标（固定 `⌘⌥⇧R`）与循环切换已保存方案（固定 `⌘⌥⇧S`）。在真实桌面环境中，这两组固定组合键容易与截图工具、窗口管理器、IDE 或输入法冲突，用户也无法按个人习惯调整为更顺手的组合键。

## Goals
1. **数据模型与持久化**：在 `AuraCursorCore` 中引入纯 Swift、跨平台可测的 `GlobalHotkeyShortcut` 模型，并在 `AuraPreferences` 中新增 `emergencyRestoreHotkey` 与 `cycleSchemeHotkey` 字段，保持对历史 `preferences.json` 的 100% 向后兼容解码。
2. **合法性校验与冲突保护**：拦截无修饰键单键、仅 `Shift` + 普通字符键、`Esc` 键、纯修饰键及两条动作之间的重复绑定；当系统或其他应用占用新组合键导致 `RegisterEventHotKey` 失败时，自动回滚到上一个可用快捷键并给出明确提示。
3. **零 TCC 快捷键录制器 UI**：新增原生 SwiftUI + AppKit 局部事件监听（`NSEvent.addLocalMonitorForEvents(matching: .keyDown)`）的快捷键设置弹窗 `GlobalHotkeysSheet`，仅在 AuraCursor 自身窗口处于录制态时捕获按键，严守零辅助功能、零输入监控 TCC 红线；主窗口与菜单栏动态显示当前绑定的快捷键文本。
4. **一键恢复默认**：支持单条快捷键重置及全部恢复默认（`⌘⌥⇧R` / `⌘⌥⇧S`）。

## Non-Goals
- 不引入任何第三方快捷键录制库（如 `KeyboardShortcuts` / `HotKey`），坚持零第三方依赖。
- 不使用 `CGEventTap` 或 `NSEvent.addGlobalMonitorForEvents`，不申请辅助功能 / 输入监控权限。
- 本期不新增第三条及以上自定义动作（如“切回上一套方案”或“单角色快捷键”），仅覆盖现有两条全局热键动作。
- 不支持双击修饰键（如双击 `⌘`）或多媒体键绑定。
