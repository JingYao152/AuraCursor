# Design: 核心领域模型与错误提示双语化（Localize Core Domain and Errors）

## Architecture Overview

本变更基于第一波已落地的 `AuraLocalizationContext`（`Thread.current.threadDictionary` 局部覆盖优先 + `NSLock` 保护的进程级 `_processLanguage`，默认 `.zhHans`），对 15 个 `AuraCursorCore` 源码文件与 `AuraSpike/CursorEngine.swift` 执行无外部依赖的双语映射与动态预设改造：

1. **静态预设动态化与不可变持久化键**
   - `BuiltinStarterPacks`：将浅色与深色两套入门包的 5 个 `BuiltinStarterCursor`（含不可变 SVG UTF-8 `Data`）抽离为 `private static let lightCursors` 与 `private static let darkCursors` 静态常量缓存；`light`、`dark`、`all` 改为 `public static var` 计算属性，仅在读取时通过 `AuraLocalizationContext.localized(zhHans:en:)` 计算 `schemeName` 与 `subtitle`，确保 `id`（`aura-studio-light` / `aura-studio-dark`）、`name`、`cursors` 字节完全稳定且无重复编码开销。
   - `CursorVisualEffect`：将 `tintPresets`（7 项）与 `stylePresets`（6 项）由 `static let` 改为 `static var`，按当前语言动态生成 `name` 与 `subtitle`，同时严格保持所有 `id`、`hex` 与 `effect` 数值一致。
   - `AppCursorRulePreset`：将 `recommended`（5 项）由 `static let` 改为 `static var`，按当前语言动态生成 `category`，严格保持 `id`、`bundleIdentifier`、`appName` 与 `defaultMode` 不变。

2. **核心领域文案与系统指针冲突提示**
   - `CursorRole`：为全部 17 个枚举值提供 `displayName`、`shortBadgeName`、`applyActionTitle`、`restoreActionTitle` 的中英映射；中文文案 100% 保持原样以保障既有 111 项单测与中文用户体验零回归，英文文案采用 macOS/Windows 通用规范术语。
   - `AppRuleActionMode` 与 `AppCursorRule.actionSummary`：按当前语言输出动作名称与摘要（含目标标签已指定/未指定分支）。
   - `AccessibilityPointerConflict.summaryMessage`：英文态采用 macOS 官方系统设置路径（`System Settings → Accessibility → Display → Pointer` 与 `"Reset Colors"`）。

3. **9 种格式解析器、导入器与 `CursorEngine` 错误文案**
   - 覆盖 `.cur`（`CurFile.swift`）、`.ani`（`AniFile.swift`）、`Install.inf` 与文件夹包（`InfParser.swift`、`FolderPackImporter.swift`）、`.zip`（`ZipArchiveReader.swift`、`ZipPackImporter.swift`）、`.cape`（`CapeFile.swift`）、Linux Xcursor（`XcursorFile.swift`）、PNG/GIF（`MediaCursorConverter.swift`）与 SVG（`SvgFile.swift`）的全部 `LocalizedError.errorDescription`、抛出详情字符串、跳过条目 `reason`、解析 `warnings`、`sourceNote` 以及默认回退名称（`InfParser.parse` 与 `CapeParser.parse` 的缺省名称参数改为 `String? = nil`，缺省时按当前语言解析，调用方传参行为完全向后兼容）。
   - 严禁拼接原生 `NSError.localizedDescription` 或未受控 `"\(error)"`：所有 `catch` 分支仅提取 `(error as? LocalizedError)?.errorDescription`，非受控错误统一回退到明确的受控中英文提示；`SvgParser` 仅提取 `(parser.parserError as NSError?)?.code` 数值错误码并输出自定义中英文案。
   - `CursorEngine.swift` 同时被 SwiftPM 的 `AuraSpike` target（独立模块，需 `import AuraCursorCore`）与 Xcode 的 `AuraCursor` 单模块 target（与 `AuraCursorCore` 源码同模块编译）引用，因此使用 `#if canImport(AuraCursorCore) / import AuraCursorCore / #endif` 条件导入，同时令 `SpikeError` 遵循 `LocalizedError` 并将全部错误提示与探针错误文案双语化。

4. **双语回归测试策略（`LocalizationTests.swift`）**
   - 复用与 `PreferencesAndSchemesTests.swift` 一致的 CJK 字符及中文标点检测函数，并通过 `AuraLocalizationContext.withLanguage(.en)` / `withLanguage(.zhHans)` 验证线程局部语言隔离，不污染默认 `.zhHans` 进程语言。
   - 系统覆盖全部 17 个 `CursorRole`、7 个着色预设、6 套样式预设、5 条推荐应用规则、4 种规则模式与 `actionSummary`、2 套内置入门包（含 SVG 字节跨语言一致性与持久化键不变性）、`AccessibilityPointerConflict`、全部 9 种格式真实负向解析输入与枚举错误覆盖（静态红线词零命中由 `./scripts/preflight-release.sh --quick --skip-tests` 统一校验）。

## Constraints & Trade-offs
- **严格独占文件边界**：严禁触碰 `UserPreferences.swift`、`DiagnosticLogger.swift`、`CorpusRegressionTests.swift`、`app/**`、`README*`、`docs/**`、`scripts/**`。
- **静态红线合规**：所有新增/修改文案与代码严禁包含 `URLSession`、`NSURLConnection`、`NWConnection`、`CFNetwork`、`CGEventTap`、`AXIsProcessTrusted` 等敏感标识符，确保 `./scripts/preflight-release.sh --quick --skip-tests` Step 2 零命中通过。
- **Swift 6 并发安全**：私有静态缓存常量均为 `Sendable` 值类型，动态属性仅读取线程安全 `AuraLocalizationContext.currentLanguage`，无共享可变全局状态。
