# Proposal: 核心领域模型与错误提示双语化（Localize Core Domain and Errors）

## Background
在第一波 `add-i18n-foundation` 合并至 `main`（`8389193`）后，`AuraCursorCore` 已经具备 `AuraLocalizationContext.currentLanguage` 与 `ResolvedAuraLanguage.localized(zhHans:en:)` 双层线程安全本地化上下文，并完成了 `UserPreferences.swift` 的双语化。然而，`AuraCursorCore` 其余 15 个核心领域与格式解析文件以及 `AuraSpike/CursorEngine.swift` 仍包含硬编码简体中文文案（包括角色名称、视觉预设、推荐应用规则、内置入门包、系统辅助功能指针冲突提示以及全部 9 种格式的错误与跳过/警告提示），且静态预设列表仍使用 `static let` 导致运行时切换语言后无法动态刷新。为支撑第二波并行开发（2A 核心层 / 2B 主窗口与菜单栏 / 2C 弹窗与控制器）并防止文件冲突，需在独立 worktree 中落地变更 `localize-core-domain-and-errors`。

## Goals
1. **动态化静态预设列表并保持持久化键不变**：
   - 将 `BuiltinStarterPacks.{light,dark,all}`、`CursorVisualEffect.{tintPresets,stylePresets}` 与 `AppCursorRulePreset.recommended` 从 `static let` 改造为计算属性 `static var`。
   - `BuiltinStarterPacks` 的 SVG 原始字节通过私有静态常量缓存，避免重复编码，仅动态计算本地化 `schemeName` 与 `subtitle`；所有 `id`、`bundleIdentifier`、`hex`、文件名与 `effect` 数值保持不变。
2. **16 个核心与引擎源码文件全量中英双语化**：
   - 完成 `CursorRole`（全部 17 个角色的 `displayName`、`shortBadgeName`、`applyActionTitle`、`restoreActionTitle`）、`AppRuleActionMode` 与 `AppCursorRule.actionSummary`、`AccessibilityPointerDetector.summaryMessage` 中英双语映射。
   - 完成全部 9 种格式解析器与导入器（`CurFile`、`AniFile`、`InfParser`、`FolderPackImporter`、`ZipArchiveReader`、`ZipPackImporter`、`CapeFile`、`XcursorFile`、`MediaCursorConverter`、`SvgFile`）以及 `CursorEngine.swift`（通过 `#if canImport(AuraCursorCore)` 兼容 SwiftPM 与 Xcode 单模块编译）的全部错误、跳过原因、警告与回退文案中英双语映射。
   - 严守离线零网络与零 TCC 静态红线：英文与中文文案中严禁出现 `URLSession`、`CGEventTap` 等红线 API 标识符，且绝不拼接原生 `NSError.localizedDescription`。
3. **双语回归测试与零回归保障（`LocalizationTests.swift`）**：
   - 新建 `spike/Tests/AuraCursorCoreTests/LocalizationTests.swift`，通过 `AuraLocalizationContext.withLanguage(.en)` 与 `withLanguage(.zhHans)` 系统断言全部 17 个角色、7 个着色色板与 6 套视觉样式预设、5 条推荐应用规则、2 套内置入门包、系统指针冲突提示以及全部 9 种格式负向解析错误在英文态零 CJK/中文标点残留、中文态零英文回退（保留既有中文语义），并验证默认上下文下既有 111 项单测 100% 原样通过。

## Non-Goals
- 不修改 `UserPreferences.swift`、`DiagnosticLogger.swift`（保留路径脱敏正则不动）、`CorpusRegressionTests.swift`、`app/**`、`README*`、`docs/**`、`scripts/**`。
- 不在本次变更中调整任何解析器安全阈值、文件格式语义、持久化 JSON Schema 或 CGS 调用逻辑。
- 不直接修改主仓库目录或将本分支合并回 `main`。
