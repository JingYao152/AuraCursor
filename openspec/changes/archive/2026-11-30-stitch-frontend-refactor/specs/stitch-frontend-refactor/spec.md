## Purpose

基于 Google Stitch Skills（`design-md` 与 `taste-design`）的设计系统规范，为 AuraCursor 建立 `.stitch/DESIGN.md` 设计真源、SwiftUI 统一设计令牌与可复用语义组件，并将单体 `ContentView.swift` 重构为高内聚的模块化桌面工作台。

## ADDED Requirements

### Requirement: Stitch 兼容设计系统真源与 SwiftUI 设计令牌
项目 MUST 在 `.stitch/DESIGN.md` 中维护包含 YAML frontmatter 与 5 大语义设计章节的设计系统真源，并在 `app/Sources/AuraDesignTokens.swift` 中以统一令牌（`AuraSpacing`、`AuraRadius`、`AuraPalette`）与可复用组件（`AuraBadge`、`AuraBannerCard`）驱动桌面端 UI，消除散落的硬编码圆角、间距与重复横幅样式。

#### Scenario: 统一设计令牌驱动材质与语义组件
- **WHEN** 主窗口渲染侧边栏卡片、状态横幅、语义角色/多倍率徽章及检查器面板
- **THEN** 所有视图均通过 `AuraDesignTokens` 令牌与 `AuraBadge` / `AuraBannerCard` 组件构建，在浅色、深色及“降低透明度”辅助模式下保持一致的对比度与视觉层级

### Requirement: 模块化分栏工作台视图拆分
应用 MUST 将原先单体的 `ContentView.swift` 拆分为职责单一的独立 SwiftUI 视图文件（`LibrarySidebarView`、`FeedbackBannersStack`、`CursorInspectorBar` 与精简后的 `ContentView` 编排壳），且拆分重构 MUST 100% 保留既有全部交互能力（导入、分组筛选、试玩、校准、13 角色应用、按应用规则、`.cape` 导出、方案管理、左撇子镜像、光标缩放与外观联动）。

#### Scenario: 重构后所有工作台功能与双配置构建零回归
- **WHEN** 运行 `xcodegen generate` 并构建 Debug 与 Release 配置，同时执行全部核心单元测试
- **THEN** 工程 0 警告、0 错误编译通过，所有 91 项单元测试全部通过，且无任何既有 UI 入口或状态绑定丢失
