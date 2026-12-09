# Proposal: 按应用规则搜索与整套方案绑定（App Rules Search & Scheme Binding）

## Background
当前 `AppRulesSheet` 支持为前台应用配置 `fallbackToSystem`（回退系统默认）、`applyEntry`（单光标）和 `applyPack`（指针包），但缺少两点关键高频能力：
1. 当规则、运行中应用或推荐预设较多时，缺少实时搜索过滤；且未运行的应用需要用户手动打开文件选择器找 `.app`。
2. 用户保存了多套精心调好热点的 `SavedCursorScheme` 后，无法在按应用规则中直接绑定某套方案（目前只能选 `pack` 或单条 `entry`）。

## Goals
1. **支持按应用绑定已保存方案（`AuraCursorCore`）**：扩展 `AppRuleActionMode` 新增 `.applyScheme`，在 `AppCursorRule` 中新增 `targetSchemeID: UUID?` 并显式实现向后兼容 `Codable`，确保旧版 `app-rules.json` 100% 平滑加载。
2. **控制器方案级前台覆盖与删除闭环（`CursorController+AppRules`）**：切入匹配 `.applyScheme` 规则的应用时，先校验目标方案与可应用角色映射再接管覆盖（避免竞态破坏基线），离开或目标方案被删除时立即无损恢复用户基线。
3. **规则弹窗本地异步扫描与实时搜索（`AppRulesSheet`）**：增加统一搜索栏，后台线程浅层扫描 `/Applications`、`~/Applications`、`/System/Applications`（含 `Utilities/`，最多 2 层），去重后实时过滤已配置规则、运行中应用、本地已安装应用与推荐预设，全程纯本地零网络、零权限弹窗。

## Non-Goals
- 不使用辅助功能或输入监控 API，仅沿用现有的 `NSWorkspace.didActivateApplicationNotification`。
- 不递归扫描全盘或深入 `.app/Contents/` 内部。
