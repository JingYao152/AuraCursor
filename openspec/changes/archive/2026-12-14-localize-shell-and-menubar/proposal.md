# Proposal: 主窗口工作台、菜单栏本地化与双端语言切换器（Localize Shell & MenuBar）

## Background
第一波国际化基座变更 `add-i18n-foundation` 已在 `main`（`8389193`）落地核心层双语语言模型（`AuraLanguage`、`ResolvedAuraLanguage`、`AuraLocalizationContext`）、3 张 String Catalog（`Shell.xcstrings`、`Sheets.xcstrings`、`Controller.xcstrings`）、无死锁查表路由 `AuraL10n` 以及 `CursorController+Localization` 与 SwiftUI 根视图 `Locale` 注入。然而，用户最常交互的 6 个主工作台与菜单栏核心视图（`ContentView`、`MenuBarView`、`CursorInspectorBar`、`LibrarySidebarView`、`CursorPlaygroundView`、`FeedbackBannersStack`）仍全部使用硬编码中文文案，且界面上尚未暴露双端语言切换入口；同时 `PlaygroundBackdrop` 仍使用中文 `rawValue`，`CursorPlaygroundView` 与 `TargetBullseyeView` 等未直接观察 `controller` 的子视图在语言切换时缺少 `@Environment(\.locale)` 重绘依赖。

## Goals
1. **6 个主工作台与菜单栏视图全量本地化（`Shell.xcstrings` + `AuraL10n.shell(...)`）**：
   - 在完整保留 `app/Resources/Shell.xcstrings` 已有两条种子词条（`shell.banner.dismiss` 与 `shell.menubar.accessibility_label`）的基础上，补充全部主工作台、工具栏、侧边栏、试玩舞台、检查器、反馈横幅与菜单栏双语词条（同时提供精准地道的 `zh-Hans` 与 `en` `translated` `stringUnit`）。
   - 将 `ContentView`、`MenuBarView`、`CursorInspectorBar`、`LibrarySidebarView`、`CursorPlaygroundView`、`FeedbackBannersStack` 内全部用户可见文案、`.help` 悬浮提示、告警弹窗（`.alert` / `.confirmationDialog`）、列表分隔符及 `.accessibilityLabel` 迁移至 `AuraL10n.shell(...)`，并遵循非计数像素尺寸/坐标/位深使用 `%@` 传 `String` 以防千位分隔符注入、浮点倍率显式转 `Double` 传参、英语单复数分键精确表达的工程规范。
2. **主窗口与菜单栏双端语言切换器**：
   - 在 `ContentView.swift` 工具栏「生命周期与安全」菜单与 `MenuBarView.swift` 菜单栏菜单中双端接入语言切换子菜单（标题采用双语自明文案 `语言 / Language` / `Language / 语言`），遍历 `AuraLanguage.allCases`，展示自明标签 `language.menuDisplayName` 并勾选当前 `controller.preferences.appLanguage`，点击调用 `controller.setAppLanguage(language)`。
3. **稳定标识符、子视图重绘依赖与英文紧凑排版**：
   - 将 `CursorPlaygroundView.swift` 中 `PlaygroundBackdrop` 的中文 `rawValue` 改为稳定英文标识（`light` / `dark` / `checkerboard`）并提供本地化 `displayName`。
   - 为 `CursorPlaygroundView`、`TargetBullseyeView` 等未直接观察 `controller` 的子视图（以及全部 6 个核心视图）声明 `@Environment(\.locale) private var locale` 并在 `body` 中建立读取依赖，确保实时切换语言时整棵视图树立即重绘。
   - 优化英文界面下的工具栏状态胶囊、试玩背景分段控件、底部检查器外观着色行/操作按钮及菜单栏文案长度与弹性布局约束，保证在 `780×540` 最小窗口下紧凑不截断。

## Non-Goals
- 本波严格不触碰 `app/project.yml`、`app/AuraCursor.xcodeproj/**`、`app/Resources/Sheets.xcstrings`、`app/Resources/Controller.xcstrings`、二级 Sheet 文件、`CursorController*.swift` 或 `spike/**`（由同波次并行轨道 2A/2C 各自独占完成）。
- 本波不在主仓库目录进行任何修改，也不直接将分支合并回 `main`。
