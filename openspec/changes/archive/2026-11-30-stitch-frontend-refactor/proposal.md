## Why

经过 17 个 OpenSpec 变更的持续演进，AuraCursor 的桌面端入口 `app/Sources/ContentView.swift` 已膨胀至 1,180+ 行，侧边栏、十余种状态横幅、底部检查器操作栏与工具栏全部耦合在同一文件中，并散落大量硬编码圆角、间距、透明度与重复标签样式。

借鉴 Google Stitch Skills（`design-md` + `taste-design`）的语义化设计系统方法论，我们需要先沉淀项目级设计真源 `.stitch/DESIGN.md`，再将前端重构为**统一设计令牌（Design Tokens）+ 高内聚可复用组件 + 清晰分层的 SwiftUI 模块**，在 100% 保留现有功能、零第三方依赖与双代 macOS 材质适配的前提下大幅提升视觉一致性与代码可维护性。

## What Changes

- 新增 Stitch 标准格式的设计系统真源 `.stitch/DESIGN.md`（含 YAML frontmatter 色彩映射与 5 大语义设计章节，可随时对接 Stitch MCP）。
- 新增 `app/Sources/AuraDesignTokens.swift`：集中定义 `AuraSpacing`、`AuraRadius`、`AuraPalette`、`AuraBadge` 语义徽章与 `AuraBannerCard` 统一横幅组件，并升级 `GlassSurface.swift` 使用校准后的描边与阴影令牌。
- 将单体 `ContentView.swift`（~1,180 行）拆分为四个高内聚视图模块：
  - `LibrarySidebarView.swift`（搜索栏、筛选分段、按包分组/平铺列表、行样式与底栏）
  - `FeedbackBannersStack.swift`（统一采用 `AuraBannerCard` 呈现导入进度、报告、崩溃恢复、辅助功能冲突、引擎健康、登录项、生命周期、重复文件、结果与错误横幅）
  - `CursorInspectorBar.swift`（光标身份与语义标签、SVG 逻辑尺寸条、操作按钮组与动画提示）
  - `ContentView.swift`（精简为分栏工作台编排壳、工具栏、状态胶囊、Sheet/Alert 与全局拖拽浮层）

## Capabilities

### New Capabilities
- `stitch-frontend-refactor`: 基于 Google Stitch `DESIGN.md` 与 `taste-design` 规范的 SwiftUI 设计令牌体系、统一语义组件与模块化桌面工作台重构。

### Modified Capabilities
- 无（保持既有 `desktop-glass-shell` 与全部 17 个主 Spec 的交互行为 100% 兼容）。

## Impact

- `.stitch/DESIGN.md`（新增）
- `app/Sources/AuraDesignTokens.swift`（新增）
- `app/Sources/LibrarySidebarView.swift`（新增）
- `app/Sources/FeedbackBannersStack.swift`（新增）
- `app/Sources/CursorInspectorBar.swift`（新增）
- `app/Sources/GlassSurface.swift`、`app/Sources/ContentView.swift`（重构精简）
