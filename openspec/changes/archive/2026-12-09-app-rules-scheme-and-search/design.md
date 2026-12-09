# Design: 按应用规则搜索与整套方案绑定（App Rules Search & Scheme Binding）

## 1. 数据模型与向后兼容（`AuraCursorCore`）
在 `spike/Sources/AuraCursorCore/AppCursorRule.swift` 中扩展：
- `AppRuleActionMode` 新增 `case applyScheme`（`displayName`: `"切换为已保存方案"`）。
- `AppCursorRule` 新增 `public var targetSchemeID: UUID?`（默认 `nil`），显式实现 `init(from decoder:)` 与 `encode(to:)`（使用 `decodeIfPresent(UUID.self, forKey: .targetSchemeID)`），确保旧版 `app-rules.json` 正常解码。
- `actionSummary` 支持 `.applyScheme` 展示 `"切换方案：\\(label)"`。
- **向后兼容签名**：扩展 `AppCursorRuleEngine.isTargetMissing(rule:availableEntryIDs:availablePackIDs:availableSchemeIDs:)`，为 `availableSchemeIDs: Set<UUID> = []` 提供默认空集合参数，保持所有现有 3 参数调用点及 `AppCursorRuleTests` 零改动通过编译；当 `rule.actionMode == .applyScheme` 时校验 `targetSchemeID` 是否在 `availableSchemeIDs` 中。

## 2. 控制器方案级覆盖与闭环（`CursorController+AppRules.swift` & `CursorController+Preferences.swift`）
- **先校验后切换（消除竞态）**：在 `enterAppRuleOverride(_ rule: AppCursorRule)` 新增 `case .applyScheme:`：
  - 先根据 `rule.targetSchemeID` 从 `savedSchemes` 查找目标方案，并基于 `resolvedMap()` 过滤出库中存在且无需校准的 `LibraryEntry` 映射；
  - 若方案缺失或有效条目为空：**在取消 `retryWorkItem` 和递增 `applyGeneration` 之前**记录区分诊断（“方案已被删除/不存在” vs “方案内光标均未完成校准”）并中止本次覆盖；若此时正处于另一条旧规则覆盖中，则显式调用 `exitActiveAppRuleOverride()` 恢复用户基线；
  - 校验通过后，复用现有 `applyTemporaryOverrideMap(_:rule:)` 完成覆盖与基线保护，离开目标应用时自动还原 `baselineEntriesByRole`。
- **方案删除闭环**：在 `deleteSavedScheme` 删除方案时，若 `activeAppRule?.targetSchemeID == deletedID`，立即调用 `exitActiveAppRuleOverride()` 恢复用户基线。

## 3. `AppRulesSheet.swift` 后台扫描、去重与实时搜索
- **UI 组件复用**：复用 `AuraDesignTokens` 胶囊、徽章与列表样式。
- **顶部实时搜索框**：`TextField("搜索应用名称、Bundle ID、方案或预设…", text: $searchQuery)` + 清空按钮；匹配字段涵盖应用本地化名称、`CFBundleDisplayName`、`CFBundleName`、`bundleIdentifier` 以及已绑定方案名称（`targetLabel`）。
- **后台线程浅层扫描（`Task.detached`）**：
  - 扫描 `/Applications`、`~/Applications`、`/System/Applications`（最多 2 层深度，覆盖 `Utilities/` 等子目录），遇到 `.app` 即提取元数据并跳过其 `.app/Contents/`；
  - 返回 `Sendable` DTO，通过 `resolvingSymlinksInPath()` 去重，并按 `configuredRules > runningApps > installedApps > recommendedPresets` 优先级对同 Bundle ID 去重；支持任务取消与弹窗内结果缓存。
- **方案选择器与状态提示**：
  - 当 `savedSchemes.isEmpty` 时禁用 `.applyScheme` 选项并给出引导提示；
  - 当规则 `isTargetMissing == true`（含绑定的方案被删）时，展示醒目的缺失状态徽章提醒重新绑定。
