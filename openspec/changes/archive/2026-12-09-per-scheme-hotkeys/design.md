# Design: 方案级直达全局快捷键（Per-Scheme Global Hotkeys）

## 1. 数据模型与向后兼容（`AuraCursorCore`）
在 `spike/Sources/AuraCursorCore/UserPreferences.swift` 的 `SavedCursorScheme` 中新增：
- `public var hotkey: GlobalHotkeyShortcut?`（默认 `nil`）
- 在 `init(from decoder:)` 中使用 `decodeIfPresent(GlobalHotkeyShortcut.self, forKey: .hotkey)`，并通过 `GlobalHotkeyShortcut.validate()` 清洗非法值（非法则安全回退 `nil`）。
- **同名覆盖保留元数据**：`SavedSchemeStore.upsert` 与 `CursorController.saveCurrentAppliedAsScheme(name:)` 按 `name.caseInsensitiveCompare` 覆盖已有方案时，MUST 保留原方案的 `id` 与 `hotkey`（仅更新角色映射与 `updatedAt`），避免覆盖保存导致已有快捷键静默丢失或残留孤立 Carbon 注册。
- **启动清洗与去重**：在 `SavedSchemeStore` 新增 `sanitizeHotkeys(in schemes: [SavedCursorScheme], reservedShortcuts: [GlobalHotkeyShortcut]) -> (schemes: [SavedCursorScheme], changed: Bool)`：按顺序过滤非法值、与 `reservedShortcuts`（`[emergencyRestoreHotkey, cycleSchemeHotkey]`）冲突的值以及跨方案重复的值（保留首个，其余清空为 `nil`）。控制器启动加载后若 `changed == true` 需写回 `schemes.json`。
- **集合查重**：为 `GlobalHotkeyShortcut` 扩充 `validate(against conflicts: [GlobalHotkeyShortcut])` 辅助校验，供双向冲突检查使用。

## 2. `GlobalHotkeyManager` 动态方案热键表
在 `app/Sources/GlobalHotkeyManager.swift` 中扩展：
- `Bindings`、`RegistrationResult`、`ActionUpdateOutcome` 均遵循 `Sendable`，回调 `onApplyScheme: (@MainActor (UUID) -> Void)?`。
- `Bindings` 中增加 `var schemeHotkeys: [UUID: GlobalHotkeyShortcut]`。
- **单调稳定 Carbon ID**：维护 `private var schemeUUIDToID: [UUID: UInt32]`、`private var schemeIDToUUID: [UInt32: UUID]` 与单调递增游标 `private var nextSchemeHotKeyID: UInt32 = 100`（仅在 `unregisterAllHotKeys()` 全量清空时重置为 `100`），避免排序下标分配在增量增删时产生 Carbon ID 碰撞。
- 维护 `private var schemeHotKeyRefs: [UUID: EventHotKeyRef]` 与 `private var lastSchemeStatuses: [UUID: OSStatus]`。
- `RegistrationResult` 保留系统动作的 `allRegistered` 语义不变，新增 `schemeRegistered: [UUID: Bool]`、`allSchemesRegistered: Bool` 及 `isSchemeRegistered(_ id: UUID) -> Bool`。
- 新增 `updateSchemeBinding(_ shortcut: GlobalHotkeyShortcut?, for schemeID: UUID) -> ActionUpdateOutcome`：
  - 先更新 `bindings.schemeHotkeys[schemeID]` 并注销该方案旧热键；
  - 遵循 `guard isEnabled && !isSuspended else { ... }`：若当前禁用或处于录制挂起态，仅记录绑定变更而不调用 `RegisterEventHotKey`；
  - 传入非 `nil` 新快捷键且处于激活态时，使用已有或新分配的 `nextSchemeHotKeyID` 注册；若 `RegisterEventHotKey` 失败，自动回滚到该方案原来的快捷键（若原为 `nil` 则保持未绑定）并返回失败状态。
- `handleHotKeyID(_ id: UInt32)` 命中 `schemeIDToUUID[id]` 时，在主线程回调 `onApplyScheme?(uuid)`。

## 3. 控制器与 UI（`CursorController` & `GlobalHotkeysSheet`）
- `CursorController+Preferences.swift`：
  - **双向互斥校验**：修改系统热键（`emergencyRestore` / `cycleScheme`）时，除校验另一条系统热键外，MUST 同时校验不与任意 `savedSchemes` 的 `hotkey` 冲突；新增 `updateSchemeHotkey(_ newShortcut: GlobalHotkeyShortcut?, for schemeID: UUID) -> String?` 校验不与两条系统热键及其他所有方案冲突，调用 `GlobalHotkeyManager.updateSchemeBinding` 并持久化 `savedSchemes`，失败自动回滚。
  - **重置全部热键语义**：`resetAllGlobalHotkeys()` 仅重置两条系统热键为默认 `⌘⌥⇧R` / `⌘⌥⇧S`；保留不冲突的方案热键，若某方案热键恰好与默认系统热键冲突，则将其清空并提示用户；另提供独立的“清除全部方案快捷键”操作。
  - **方案增删同步**：`saveCurrentAppliedAsScheme` 覆盖或 `deleteSavedScheme` 删除方案时，同步更新/注销 `GlobalHotkeyManager` 中对应方案热键。
- `GlobalHotkeysSheet.swift`：
  - 扩大弹窗尺寸（如 `.frame(width: 540, height: 500)`）并采用 `ScrollView` 包裹内容，避免方案较多时溢出截断。
  - 统一 `RecorderTarget { case global(GlobalHotkeyAction); case scheme(UUID) }` 驱动 `HotkeyRecorderSession`；若录制期间目标方案被外部删除，自动执行 `stop()` 取消录制。
  - 新增“已保存方案直达快捷键”分区（无方案时显示温和空态提示；每行显示方案名、角色数、状态徽章、录制胶囊与“清除绑定”按钮）。
- **代码安全规范**：Swift 源码字符串及块注释中严禁出现系统受限权限关键字。
