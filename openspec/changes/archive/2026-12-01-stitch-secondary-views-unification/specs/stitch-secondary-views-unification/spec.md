## Purpose

将 AuraCursor 全部二级工作台视图与弹窗（试玩舞台、热点校准、按应用规则、导入结果汇总、首次启动披露、多方案选择器）统一接入 Google Stitch 设计系统真源（`.stitch/DESIGN.md`）与 `AuraDesignTokens` 令牌组件层，消除全应用剩余的硬编码样式漂移。

## ADDED Requirements

### Requirement: 弹窗与二级视图复用组件层
`app/Sources/AuraDesignTokens.swift` MUST 提供统一的 `AuraSheetHeader`、`AuraSectionHeader` 与 `AuraStatusDot` 组件及语义色令牌，并在 `.stitch/DESIGN.md` 中同步记录弹窗结构规范与菜单栏原生系统菜单约束。

#### Scenario: 所有弹窗共享一致的头尾结构与窗口玻璃背景
- **WHEN** 用户打开热点校准工作台、按前台应用规则、首次启动安全说明或指针方案选择器弹窗
- **THEN** 所有弹窗均通过 `AuraSheetHeader`、`AuraSpacing`、`AuraRadius` 与 `.auraWindowGlassBackground()` 渲染，在浅色、深色及“降低透明度”模式下保持一致的视觉层级与边距节奏

### Requirement: 全部二级视图接入 Stitch 设计令牌
`CursorPlaygroundView`、`HotspotCalibrationView`、`AppRulesSheet`、`ImportReportView`、`FirstLaunchDisclosureView` 与 `SchemePickerSheet` MUST 统一采用 `AuraSpacing`、`AuraRadius`、`AuraPalette`、`AuraBadge`、`AuraBannerCard` 与 `AuraStatusDot` 替代散落的硬编码圆角、间距与重复手写胶囊，且 MUST 100% 保留全部交互、键盘快捷键（方向键/Shift 微调、ESC/Return）与无障碍标签。

#### Scenario: 二级视图统一重构后双配置构建与回归零异常
- **WHEN** 执行 `swift test --disable-sandbox`、`xcodegen generate` 与 Debug / Release `xcodebuild`
- **THEN** 工程 0 警告、0 错误通过，91 项核心单元测试全部通过，且所有二级视图交互与无障碍行为零回归
