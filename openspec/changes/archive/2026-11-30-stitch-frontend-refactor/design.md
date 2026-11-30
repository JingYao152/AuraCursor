## Context

AuraCursor 是原生 macOS 15+ SwiftUI 桌面应用（零第三方依赖）。虽然 Google Stitch MCP 的屏幕生成技能面向 Web/React 生态且需要远程 Stitch MCP 服务，但其 `design-md` 与 `taste-design` 规范（以 `.stitch/DESIGN.md` 为单一设计真源、校准色彩/字号/圆角/间距令牌、组件化去重）完全适用于 SwiftUI 桌面端重构。

## Goals / Non-Goals

**Goals:**
- 产出标准 `.stitch/DESIGN.md`，后续用户如在 Claude Code / Antigravity / Cursor 中接入 Stitch MCP 可直接同步使用。
- 抽出 `AuraDesignTokens.swift`（令牌 + `AuraBadge` + `AuraBannerCard`），统一全部状态横幅与徽章的视觉规范。
- 将 ~1,180 行的 `ContentView.swift` 拆分为 `LibrarySidebarView`、`FeedbackBannersStack`、`CursorInspectorBar` 与精简编排壳 `ContentView`，提升可读性与后续迭代效率。

**Non-Goals:**
- 不引入任何第三方 SwiftUI/Web 依赖，不改动任何 `AuraCursorCore` 业务与 CGS 底层逻辑。
- 不改变既有 17 个主 Spec 约束的外部交互契约。

## Decisions

- `app/project.yml` 已采用 `- path: Sources` 自动收录 `app/Sources/` 下全部 `.swift` 文件，因此拆分后的新视图文件只需放入 `app/Sources/` 并运行 `xcodegen generate` 即可自动纳入构建目标。
- 保持 `CursorController.shared` 的单一状态源与 SwiftUI `@ObservedObject` 绑定，拆分后的子视图均通过 `@ObservedObject` / 闭包回调解耦。
