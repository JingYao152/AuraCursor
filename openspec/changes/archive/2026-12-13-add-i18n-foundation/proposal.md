# Proposal: 中英双语国际化基座（Bilingual i18n Foundation）

## Background
当前 AuraCursor（macOS 15+ 原生光标定制工具）在 `AuraCursorCore` 偏好模型、应用层 String Catalog（`.xcstrings`）、`Info.plist` / `project.yml` 打包配置以及 SwiftUI 环境区域设置注入方面尚无统一的国际化基座：所有核心层文案硬编码为简体中文，工程未声明 `zh-Hans` / `en` 本地化资源表，应用也无法在「跟随系统」「简体中文」「English」间安全切换或隔离并发单测语言状态。为支撑后续全量 UI 与控制器双语迁移并避免与并行英文 README 轨道产生文件冲突，需先在独立 worktree 中落地第一波国际化基座变更 `add-i18n-foundation`。

## Goals
1. **核心层语言模型与双层线程安全上下文（`spike/Sources/AuraCursorCore/UserPreferences.swift`）**：
   - 新增 `AuraLanguage`（`system` / `zhHans = "zh-Hans"` / `en = "en"`，含自明菜单标签 `跟随系统 (System)` / `简体中文` / `English`）与 `ResolvedAuraLanguage`（`zhHans` / `en`），并提供纯函数 `resolved(preferredLanguages:)` 按序匹配首个语言主子标签（`zh*` → `.zhHans`、`en*` → `.en`，其余回退 `.en`，不因地区码 `-CN` 误判 `en-CN`）。
   - 在 `AuraPreferences` 中新增向后兼容字段 `appLanguage: AuraLanguage = .system`（旧版 JSON 缺省或无效值均安全回退 `.system`）。
   - 新增 `AuraLocalizationContext`，采用 `Thread.current.threadDictionary` 线程局部覆盖优先 + `NSLock` 保护的进程级 `_processLanguage`（默认 `.zhHans`）双层机制，提供 `setProcessLanguage(_:)` 与 `withLanguage(_:operation:) rethrows`（`defer` 精确还原局部覆盖且严禁持锁执行闭包）。
   - 将 `UserPreferences.swift` 内全部既有用户可见文案（`LibraryViewMode`、`LibraryFilterMode`、`GlobalHotkeyAction`、`GlobalHotkeyValidationError`、`SavedCursorScheme` 空名回退）完成中英双语化，并补充单元测试覆盖语言解析、JSON 兼容与多线程局部语言隔离。
2. **应用层 String Catalog、本地化路由与构建管线（`app/`）**：
   - 规范 `app/Info.plist`（`CFBundleDevelopmentRegion = zh-Hans`、`CFBundleLocalizations = [zh-Hans, en]`，完整保留 3 个 `$(...)` 版本占位符）与 `app/project.yml`（`developmentLanguage: zh-Hans`、group 模式挂载 `Resources`、`STRING_CATALOG_GENERATE_SYMBOLS: NO`）。
   - 创建合法 v1.0 的 `app/Resources/{Shell,Sheets,Controller}.xcstrings`（`sourceLanguage: "zh-Hans"`），每张表均预置带显式 `zh-Hans` 与 `en` `translated` `stringUnit` 的真实种子词条，确保 XcodeGen 固化 `knownRegions = (Base, en, "zh-Hans")` 且构建后产出全部 6 个 `.lproj/*.strings`。
   - 新建 `app/Sources/AuraL10n.swift`（仅读取 `AuraLocalizationContext.currentLanguage`，严禁引用 `CursorController.shared` 以杜绝 `init` 死锁；缓存 `.lproj` 子 `Bundle`；提供 `shell` / `sheets` / `controller` 查询与带 `Locale` 的 64 位安全格式化方法）。
   - 新建 `app/Sources/CursorController+Localization.swift`，提供 `resolvedLanguage`、`effectiveLocale`、`syncLocalizationContext()` 与 `setAppLanguage(_:)`；仅在 `CursorController.swift` 的 `init` 中 `preferences = preferencesStore.load()` 下一行新增 `syncLocalizationContext()`。
   - 更新 `AuraCursorApp.swift`（同时为 `ContentView()` 与 `MenuBarView()` 注入 `.environment(\.locale, controller.effectiveLocale)` 并本地化菜单栏无障碍标签）与 `AuraDesignTokens.swift`（`AuraBannerCard` 声明 `@Environment(\.locale)` 并本地化关闭横幅提示）。

## Non-Goals
- 本波不修改 `README.md`、`README.en.md`、`docs/**`、`scripts/**`、`packaging/**` 或未列入独占白名单的其他 Swift 视图/控制器文件。
- 因 `CursorController.swift` 严格限定仅在 `init` 中新增 1 行 `syncLocalizationContext()` 且 `crashRecoveryNotice` 在该文件内为 `@Published private(set) var`，本波 `setAppLanguage(_:)` 暂不直接改写 `crashRecoveryNotice`（留待第二波本地化 `CursorController.swift` 时一并解锁访问权限并重刷）。
- 本波不在界面上暴露语言切换器 UI 入口（由后续 UI 国际化波次接入 `setAppLanguage(_:)`）。
