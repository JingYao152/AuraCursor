## 1. Stitch 设计系统真源与设计令牌层

- [x] 1.1 创建 `.stitch/DESIGN.md`（符合 Google Stitch `design-md` + `taste-design` 规范，含 YAML frontmatter 色彩映射与 5 大语义章节）
- [x] 1.2 新增 `app/Sources/AuraDesignTokens.swift`：定义 `AuraSpacing`、`AuraRadius`、`AuraPalette`、`AuraBadge` 与 `AuraBannerCard`
- [x] 1.3 更新 `app/Sources/GlassSurface.swift`：接入 `AuraRadius` 令牌与校准后的描边/阴影层次

## 2. 单体 `ContentView.swift` 模块化拆分重构

- [x] 2.1 新增 `app/Sources/LibrarySidebarView.swift`：独立承载搜索、分段筛选、按包分组/平铺列表、右键菜单与底栏统计
- [x] 2.2 新增 `app/Sources/FeedbackBannersStack.swift`：使用 `AuraBannerCard` 统一重构全部状态与异常反馈横幅
- [x] 2.3 新增 `app/Sources/CursorInspectorBar.swift`：独立承载底部光标信息、语义徽章、SVG 逻辑尺寸选择器与操作按钮组
- [x] 2.4 重构 `app/Sources/ContentView.swift`：精简为分栏工作台编排壳、工具栏、状态胶囊、Sheet/Alert 与全局拖拽浮层

## 3. 回归构建、校验与归档

- [x] 3.1 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate stitch-frontend-refactor --type change` 确认 0 警告、0 错误通过
- [x] 3.2 同步主 Spec、归档并按主题提交到 Git
