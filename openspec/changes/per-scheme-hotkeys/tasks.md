# Tasks: 方案级直达全局快捷键（Per-Scheme Global Hotkeys）

## 1. 模型与校验（`AuraCursorCore`）
- [x] 在 `spike/Sources/AuraCursorCore/UserPreferences.swift` 为 `SavedCursorScheme` 增加 `hotkey: GlobalHotkeyShortcut?`（含向后兼容解码与非法清洗），确保 `SavedSchemeStore.upsert` 同名覆盖时保留 `id` 与 `hotkey`。
- [x] 在 `SavedSchemeStore` 新增 `sanitizeHotkeys(in:reservedShortcuts:)` 启动去重/冲突清洗，并在 `GlobalHotkeyShortcut` 扩充 `validate(against conflicts: [GlobalHotkeyShortcut])`。

## 2. 管理器与控制器联动（`App`）
- [x] 扩展 `app/Sources/GlobalHotkeyManager.swift` 支持动态 `schemeHotkeys: [UUID: GlobalHotkeyShortcut]`（单调递增 Carbon ID 映射、`isEnabled && !isSuspended` 门控、`Sendable` 模型、单条更新与回滚、`onApplyScheme` 回调）。
- [x] 在 `CursorController.swift`、`CursorController+Preferences.swift` 中接入启动清洗、双向互斥校验、方案覆盖/删除热键同步及 `resetAllGlobalHotkeys()` 冲突清理语义。

## 3. UI 录制与测试
- [x] 扩展 `app/Sources/GlobalHotkeysSheet.swift` 统一 `RecorderTarget`（全局动作 + 方案直达），调整弹窗高度与 `ScrollView`、增加方案空态/状态徽章/清除按钮及方案删除时中止录制保护。
- [x] 在 `PreferencesAndSchemesTests.swift`（及控制器/管理器单测）补充 4 项回归测试：
  1. `SavedSchemeStore.upsert` 同名覆盖保留 `id` 与 `hotkey`；
  2. `sanitizeHotkeys` 自动清空重复绑定及与系统热键冲突的绑定；
  3. 双向冲突拦截（修改系统热键撞方案热键被拒绝，修改方案热键撞系统热键被拒绝）；
  4. `GlobalHotkeyManager` 增量增删方案时 Carbon ID 单调不碰撞且注销彻底。
- [x] 在独立 worktree 运行 `swift test --disable-sandbox`、`xcodebuild Debug` 与 `./scripts/preflight-release.sh --quick --skip-tests`。
