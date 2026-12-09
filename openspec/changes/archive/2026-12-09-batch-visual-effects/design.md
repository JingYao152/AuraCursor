# Design: 全局视觉效果预设与批量调色（Batch Visual Effects & Presets）

## 1. 风格预设模型（`AuraCursorCore`）
在 `spike/Sources/AuraCursorCore/CursorVisualEffect.swift` 中新增 `CursorVisualStylePreset`：
```swift
public struct CursorVisualStylePreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let effect: CursorVisualEffect
}
```
内置离线预设（`CursorVisualEffect.stylePresets`）：
- **还原原色**（`.none`）
- **赛博青光**（`#06B6D4`, intensity `0.82`, shadow `0.36`）
- **暖琥珀**（`#F59E0B`, intensity `0.78`, shadow `0.38`）
- **护眼高对比黄**（`#FACC15`, intensity `0.90`, shadow `0.48`）
- **矢量柔光紫**（`#8B5CF6`, intensity `0.78`, shadow `0.42`）
- **曜石投影**（`tintHex: nil`, shadow `0.50`）

## 2. `CursorLibrary` 批量元数据更新
在 `app/Sources/CursorLibrary.swift` 中新增：
- `func updateVisualEffect(forIDs ids: [UUID], effect: CursorVisualEffect) throws -> [LibraryEntry]`：
  - 对传入 `ids` 去重并忽略库中不存在的 ID；
  - 将 `effect.isIdentity ? nil : effect` 写入匹配条目；若所有匹配条目的 `visualEffect` 均无变化，则直接返回空数组并跳过磁盘写入；
  - 单次内存更新后调用 `try save(updated)` 原子落盘，避免循环内重复写盘 N 次 `library.json`。

## 3. 控制器批量应用、App Rule 隔离与单次刷新（`CursorController+Preferences.swift`）
- **健康检查与竞态防护**：批量注册系统角色前检查 `healthState.canApply` 与 `engine.canApply(role:)`；开始批量注册前取消 `retryWorkItem` 并递增 `applyGeneration`。
- **App Rule 覆盖隔离**：
  - 当 `hasActiveAppRuleOverride` 为真时，以 `baselineEntriesByRole`（而非 `appliedEntryIDsByRole`）作为基线来源；仅对当前未被 App Rule 覆盖的角色（即 `appliedEntryIDsByRole[role] == baselineEntriesByRole[role]?.id`）实时重注册系统光标，避免覆盖当前前台应用的临时规则；
  - 退出 App Rule 覆盖（`exitActiveAppRuleOverride`）时，按 `id` 从 `CursorLibrary` 重载最新的 `LibraryEntry`（携带最新 `visualEffect`）后再恢复基线。
- **预检与容错刷新**：
  - 落盘前先为受影响已应用角色执行 `makeImportedCursor` 预检，避免无效配置污染状态；
  - 逐角色调用 `registerCursorToSystem(..., refresh: false, allowSnapshotCreation: false)` 时收集单角色错误而不中断其余角色；只要至少 1 个角色注册成功，末尾统一调用一次 `engine.refreshCursor()`，并将失败详情聚合写入 `errorMessage`。
- **缩略图与缓存同步**：对所有受影响条目刷新 `cacheSummary` 与侧边栏首帧缩略图（非当前已应用条目仅刷新首帧静态缩略图，避免主线程全帧渲染 `.ani`）。
- **单步撤销快照**：在内存中保存最近一次批量操作前的 `[UUID: CursorVisualEffect?]` 快照，支持单步撤销恢复。
- 新增方法：
  1. `applyVisualEffect(_ effect: CursorVisualEffect, toPackID packID: UUID, schemeName: String? = nil)`：按 `packID`（若同包存在多套 `schemeName` 且参数非空则按 `(packID, schemeName)` 精确作用域）筛选条目，更新元数据、刷新缩略图并同步未覆盖的已应用角色（绝不自动绑定未应用条目）。
  2. `applyVisualEffectToAllAppliedRoles(_ effect: CursorVisualEffect)`：收集用户基线已应用角色对应的唯一 `entry.id` 列表，批量更新元数据并统一刷新未覆盖角色。
  3. `undoLastBatchVisualEffect()`：恢复最近一次批量修改前快照。

## 4. `CursorInspectorBar.swift` 交互入口
- 复用 `AuraDesignTokens` 胶囊与菜单样式，在 `visualEffectRow` 旁增加清晰的层级区分：
  - **风格预设**（`Menu`）：仅作用于当前选中光标，快速套用 `CursorVisualEffect.stylePresets`。
  - **批量应用**（`Menu`）：
    - “将当前效果应用到整套指针包（N 项）”（仅当同组条目数 `>= 2` 时显示）
    - “将当前效果应用到全部已应用系统角色（M 项）”（当 `hasAnyAppliedCursor` 时显示）
    - “批量还原原色”与“撤销上次批量调色”（存在撤销快照时可用）
