# Tasks: 按应用规则搜索与整套方案绑定（App Rules Search & Scheme Binding）

## 1. 核心模型与向后兼容（`AuraCursorCore`）
- [x] 在 `spike/Sources/AuraCursorCore/AppCursorRule.swift` 扩展 `AppRuleActionMode.applyScheme`、`AppCursorRule.targetSchemeID`（含显式 `Codable` 解码/编码）及 `isTargetMissing(..., availableSchemeIDs: Set<UUID> = [])`。
- [x] 在 `spike/Tests/AuraCursorCoreTests/AppCursorRuleTests.swift` 补充 `.applyScheme` 编码、旧版 `app-rules.json` 兼容解码、缺失方案校验及既有 3 参数调用兼容性测试。

## 2. 控制器方案级覆盖与闭环（`App`）
- [x] 在 `app/Sources/CursorController+AppRules.swift` 实现 `enterAppRuleOverride` 的 `.applyScheme` 分支（先校验方案存在性与可应用条目再操作 `retryWorkItem`/`applyGeneration`，无效且处于旧覆盖时退出覆盖，区分缺失与未校准诊断）。
- [x] 在 `CursorController+Preferences.swift` 的删除方案流程中增加 `activeAppRule?.targetSchemeID == deletedID` 时的立即退出覆盖闭环。

## 3. 规则弹窗搜索与验证
- [x] 更新 `app/Sources/AppRulesSheet.swift`（复用 `AuraDesignTokens`）：接入 `.applyScheme` 动作与方案选择器（无方案时禁用并提示、目标缺失时徽章提醒）、实时搜索框（匹配名称/Bundle ID/方案名）及后台 `Task.detached` 两层 `.app` 去重扫描。
- [x] 在独立 worktree 运行 `swift test --disable-sandbox`、`xcodebuild Debug` 与 `./scripts/preflight-release.sh --quick --skip-tests`。
