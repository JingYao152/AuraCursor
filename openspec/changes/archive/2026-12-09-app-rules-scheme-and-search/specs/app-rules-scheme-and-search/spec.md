## Purpose

扩展 AuraCursor 按前台应用自动规则能力：支持直接绑定已保存光标方案（`SavedCursorScheme`），并在规则管理弹窗中提供零权限的应用搜索与本地已安装应用快速选取。

## Requirements

### Requirement: 应用规则支持绑定已保存方案、向后兼容与删除闭环
`AppRuleActionMode` MUST 支持 `.applyScheme`，`AppCursorRule` MUST 新增可选 `targetSchemeID: UUID?` 并向后兼容解码不含该字段的旧版 `app-rules.json`；`isTargetMissing` MUST 保持向后兼容默认参数并校验绑定方案是否存在；当匹配到 `.applyScheme` 规则的应用成为前台应用时，控制器 MUST 先校验目标方案有效性再接管覆盖并在离开应用或目标方案被删除时立即还原用户基线。

#### Scenario: 切入与离开绑定方案的应用自动切换与还原
- **WHEN** 用户为 Xcode 配置 `.applyScheme` 并绑定“极客深色”方案后切换至 Xcode，随后切回 Finder（或期间删除该方案）
- **THEN** 进入 Xcode 时系统光标临时切换为“极客深色”，切回 Finder 或删除目标方案时立即恢复用户基线光标

### Requirement: 零权限本地应用搜索与后台浅层已安装应用枚举
`AppRulesSheet` MUST 提供实时搜索框过滤已配置规则、运行中应用、推荐预设与本地标准应用目录（最多 2 层、不进入 `.app/Contents/`）中的去重 `.app` 列表，扫描 MUST 在后台线程执行且不得申请任何系统权限或发起网络请求。

#### Scenario: 按名称或 Bundle ID 实时过滤应用列表
- **WHEN** 用户在 `AppRulesSheet` 搜索框输入 `Safari` 或 `com.apple.Safari`（或已绑定方案名）
- **THEN** 列表即时筛选出匹配规则、应用或预设，支持一键添加规则
