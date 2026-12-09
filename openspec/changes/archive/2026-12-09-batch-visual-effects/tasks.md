# Tasks: 全局视觉效果预设与批量调色（Batch Visual Effects & Presets）

## 1. 预设模型与核心测试（`AuraCursorCore`）
- [x] 在 `spike/Sources/AuraCursorCore/CursorVisualEffect.swift` 新增 `CursorVisualStylePreset` 与 `CursorVisualEffect.stylePresets`。
- [x] 在 `spike/Tests/AuraCursorCoreTests/CursorVisualEffectTests.swift` 补充预设合法性与批量渲染回归测试。

## 2. 批量元数据更新与控制器刷新（`App`）
- [x] 在 `app/Sources/CursorLibrary.swift` 新增 `updateVisualEffect(forIDs:effect:)`（使用 `try save(updated)`，支持 ID 去重、缺失忽略、无变更跳过写盘）。
- [x] 在 `app/Sources/CursorController+Preferences.swift` 新增 `applyVisualEffect(_:toPackID:schemeName:)`、`applyVisualEffectToAllAppliedRoles(_:)` 与 `undoLastBatchVisualEffect()`（含健康门控、`applyGeneration` 递增与 `retryWorkItem` 取消、`makeImportedCursor` 预检、App Rule 基线隔离与退出重载、单次 `engine.refreshCursor()` 及首帧缩略图/摘要缓存同步）。

## 3. Inspector 批量 UI 与验证
- [x] 更新 `app/Sources/CursorInspectorBar.swift`（复用 `AuraDesignTokens`），在视觉效果区区分“风格预设（当前项）”与“批量应用（整包 >=2 项 / 全部已应用角色 / 批量还原 / 撤销）”。
- [x] 在独立 worktree 运行 `swift test --disable-sandbox`、`xcodebuild Debug` 与 `./scripts/preflight-release.sh --quick --skip-tests`。
