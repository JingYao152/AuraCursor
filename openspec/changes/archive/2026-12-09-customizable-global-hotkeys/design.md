# Design: 自定义全局快捷键（Customizable Global Hotkeys）

## 1. 数据模型（`AuraCursorCore`）
在 `spike/Sources/AuraCursorCore/UserPreferences.swift` 中新增 `GlobalHotkeyAction`、`GlobalHotkeyValidationError` 与 `GlobalHotkeyShortcut`（纯 Foundation，不依赖 Carbon 头文件，支持跨平台单元测试）：

```swift
public enum GlobalHotkeyAction: String, Codable, Equatable, Sendable, CaseIterable {
    case emergencyRestore
    case cycleScheme
}

public enum GlobalHotkeyValidationError: Error, Equatable, Sendable, LocalizedError {
    case modifierOnlyKey
    case reservedEscapeKey
    case unsupportedKey
    case missingRequiredModifier
    case reservedSystemShortcut(String)
    case duplicateBinding
}

public struct GlobalHotkeyShortcut: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var carbonModifiers: UInt32 // 仅保留 cmd(0x0100) / shift(0x0200) / option(0x0800) / control(0x1000)

    public static let cmdFlag: UInt32 = 0x0100
    public static let shiftFlag: UInt32 = 0x0200
    public static let optionFlag: UInt32 = 0x0800
    public static let controlFlag: UInt32 = 0x1000
    public static let supportedModifiersMask: UInt32 = cmdFlag | shiftFlag | optionFlag | controlFlag

    public static let defaultEmergencyRestore = GlobalHotkeyShortcut(
        keyCode: 15, // kVK_ANSI_R
        carbonModifiers: cmdFlag | optionFlag | shiftFlag
    )
    public static let defaultCycleScheme = GlobalHotkeyShortcut(
        keyCode: 1, // kVK_ANSI_S
        carbonModifiers: cmdFlag | optionFlag | shiftFlag
    )
}
```

- **掩码归一化**：`init` 与 `init(from:)` 均执行 `carbonModifiers & supportedModifiersMask`，过滤 CapsLock / Fn / NumericPad 等无关标志位。`NSEvent.ModifierFlags` 到 Carbon 掩码的转换由 App 层（`GlobalHotkeysSheet.swift`）负责，`AuraCursorCore` 不依赖 AppKit。
- **受支持键码表与非连续功能键集合**：
  - 使用显式 `Set<UInt32>` 定义 macOS 非连续功能键键码集合（`F1`–`F19`：`122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80`），绝不做连续区间判断。
  - 使用显式 `Dictionary<UInt32, String>` 定义全部受支持键码（字母 `A-Z`、数字 `0-9`、常用标点符号、`Space`、`Return`、`Tab`、`Delete`、`ForwardDelete`、`↑↓←→`、`F1`–`F19`）。不在映射表中的 `keyCode` 在 `validate()` 中返回 `.unsupportedKey`。
- **展示文本（`displayString`）**：
  - **刻意保持 AuraCursor 既有修饰键顺序 `⌘`、`⌥`、`⇧`、`⌃`**（与现有 UI/文档中的 `⌘⌥⇧R`、`⌘⌥⇧S` 保持一致，避免既有文案突变），并在代码注释与单测中显式说明。
- **合法性校验（`validate(against other: GlobalHotkeyShortcut?)`）**：
  1. 拒绝纯修饰键 keyCode（Command/Shift/Option/Control/CapsLock/Function）-> `.modifierOnlyKey`。
  2. 拒绝 `Esc`（`keyCode == 53`），保留用于取消录制 -> `.reservedEscapeKey`。
  3. 拒绝未在受支持键码映射表中的按键 -> `.unsupportedKey`。
  4. 非功能键（不在 `functionKeyCodes` 集合内）必须至少包含 `⌘`、`⌥`、`⌃` 之一 -> `.missingRequiredModifier`。
  5. 拒绝系统高危及常用全局编辑组合 -> `.reservedSystemShortcut`：
     - 系统级：`⌘Q`、`⌘W`、`⌘H`、`⌘M`、`⌘,`、`⌘Tab`、`⌘Space`、`⌘⌥Esc`、`⌘⌃Q`
     - 单 `⌘` 常用编辑键：`⌘C`、`⌘V`、`⌘X`、`⌘A`、`⌘Z`、`⌘S`
  6. 若与另一条动作的绑定相同 -> `.duplicateBinding`。

## 2. `AuraPreferences` 向后兼容与两阶段清洗
在 `AuraPreferences` 新增：
- `public var emergencyRestoreHotkey: GlobalHotkeyShortcut`（默认 `.defaultEmergencyRestore`）
- `public var cycleSchemeHotkey: GlobalHotkeyShortcut`（默认 `.defaultCycleScheme`）

在 `init(from decoder:)` 中执行**两阶段安全清洗**：
1. 分别 `decodeIfPresent` 两条快捷键，缺省则回退各自默认值；分别调用单条 `validate(against: nil)`，非法则回退各自默认值。
2. 再次检查两条快捷键是否相等（覆盖“紧急恢复被改为 `⌘⌥⇧S` 且循环切方案损坏回退为 `⌘⌥⇧S`”的交叉重复边界）；若仍相等，则将两条同时回退为 `(.defaultEmergencyRestore, .defaultCycleScheme)`。

## 3. 零 TCC `GlobalHotkeyManager` 正交状态机与按动作原子更新
升级 `app/Sources/GlobalHotkeyManager.swift`：
- **状态机正交性**：分离 `isEnabled: Bool`、`isSuspended: Bool` 与 `bindings: Bindings`；实际向 Carbon 注册的条件严格为 `isEnabled && !isSuspended`。
- **单次 `InstallEventHandler` 防重入**：`InstallEventHandler` 仅在首次需要注册且 `eventHandlerRef == nil` 时安装一次，并在 `deinit` 释放；后续热键变更、暂停与恢复仅调用 `RegisterEventHotKey` / `UnregisterEventHotKey`，杜绝重复安装导致单次按键多次回调。
- **按动作细粒度重注册与回滚**：
  - `updateBinding(_ shortcut: GlobalHotkeyShortcut, for action: GlobalHotkeyAction) -> ActionRegistrationOutcome`：
    - 仅注销并重新注册**变更的那一条动作**，不动摇另一条已生效热键。
    - 若新快捷键 `RegisterEventHotKey` 失败（被系统/第三方占用），立即尝试重新注册旧快捷键并返回详细结果（区分“新键失败但旧键已成功回滚”与“新键失败且旧键回滚也失败”）。
  - `apply(enabled: Bool, bindings: Bindings) -> RegistrationResult`：用于启动初始化、总开关切换及「全部恢复默认」的原子批量更新，逐条返回每条动作的注册状态与 `OSStatus`。
- **控制器实时状态闭环（`CursorController` & `CursorController+Preferences.swift`）**：
  - 维护 `@Published var hotkeyRegistrationResult: GlobalHotkeyManager.RegistrationResult`（覆盖启动初始化、总开关开启、单条修改、全部恢复默认四种入口），诚实反映每条动作当前是否注册成功或被占用。
  - 当总开关关闭（`globalHotkeysEnabled == false`）时修改快捷键：仍执行完整静态合法性与重复校验并持久化，不激活系统注册；重新开启总开关时统一注册并上报冲突状态。
  - `resetAllGlobalHotkeys()` 一次性以 `(.defaultEmergencyRestore, .defaultCycleScheme)` 原子更新，避免交叉绑定（如紧急恢复为 `⌘⌥⇧S`）时按单条顺序重置触发 `.duplicateBinding`。

## 4. 零 TCC 录制器弹窗 UI（`GlobalHotkeysSheet.swift`）与红线合规
- 严格遵循 `.stitch/DESIGN.md`、`AuraDesignTokens` / `GlassSurface` 与 `AppRulesSheet.swift` 风格（`AuraSheetHeader`、`AuraBannerCard`、`auraWindowGlassBackground()`、`auraGlassButtonStyle`）。
- **录制态事件拦截与防泄漏生命周期**：
  - 仅在用户点击某行录制胶囊进入录制态时，注册局部监听 `NSEvent.addLocalMonitorForEvents(matching: .keyDown)` 与 `NSEvent.addLocalMonitorForEvents(matching: .flagsChanged)`（实时预览当前按住的修饰键，同样零 TCC）。
  - `.keyDown` monitor 中：忽略 `event.isARepeat == true`（返回 `nil` 吞噬）；按 `Esc` 取消录制并**返回 `nil`**（防止透传关闭整个 Sheet）；按下合法或非法按键均**返回 `nil`**，避免透传触发 `.defaultAction` 或系统提示音。
  - 录制态下「完成」按钮条件移除 `.keyboardShortcut(.defaultAction)`。
  - 封装单一 `stopRecording()` 清理入口（移除全部 local monitor + 调用 `controller.setGlobalHotkeysSuspended(false)`），在捕获完成、`Esc` 取消、切换录制行、切换总开关、`onDisappear` 以及 `NSApplication.didResignActiveNotification` / `NSWindow.didResignKeyNotification` 时无条件执行。
- **静态扫描红线约束**：`scripts/preflight-release.sh` 会扫描 `app/Sources` 与 `spike/Sources` 中非 `//` 行的 `TCC_API_PATTERN` 关键词，因此在源码字符串字面量与 `/* */` 注释中**禁止出现**相关受禁 API 名称。
- **动态文案同步**：`ContentView.swift`、`MenuBarView.swift` 与 `CursorController.swift` 的开关标签与触发提示均动态读取 `preferences.emergencyRestoreHotkey.displayString` 与 `preferences.cycleSchemeHotkey.displayString`。
