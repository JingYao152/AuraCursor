# Design: 中英双语国际化基座（Bilingual i18n Foundation）

## Architecture Overview

本波采用「核心层无依赖双层上下文 + 应用层 String Catalog 缓存路由 + SwiftUI Locale 环境注入」三层解耦架构：

1. **核心层（`AuraCursorCore` — `UserPreferences.swift`）**
   - `AuraLanguage`：`system`、`zhHans = "zh-Hans"`、`en = "en"`；提供自明标签 `跟随系统 (System)` / `简体中文` / `English`，确保用户在任意语言下均能识别并切回目标语言。
   - `ResolvedAuraLanguage`：`zhHans = "zh-Hans"`、`en = "en"`；直接映射 `.lproj` 目录名与 `Locale(identifier:)`。
   - 语言解析纯函数 `AuraLanguage.resolved(preferredLanguages:)`：当偏好为 `.system` 时，按序扫描 `preferredLanguages`，仅解析首个由 `-`/`_`/`@`/`.` 分隔的主语言子标签（`primaryLanguageSubtag`）：命中 `"zh"` 返回 `.zhHans`，命中 `"en"` 返回 `.en`，跳过未支持语言继续向后匹配，全部未命中或空列表回退 `.en`；不读取地区子标签，彻底避免将 `en-CN` 误判为中文。
   - `AuraLocalizationContext`：
     - 线程局部覆盖层：读写 `Thread.current.threadDictionary["com.auracursor.localization.threadLanguageOverride"]`，优先级高于进程级状态，供并发单测与隔离任务通过 `withLanguage(_:operation:) rethrows` 临时切换语言，并通过 `defer` 保证异常抛出时也能精确恢复原值。
     - 进程级默认层：由 `NSLock` 保护的 `_processLanguage: ResolvedAuraLanguage = .zhHans`，提供 `processLanguage` 与 `setProcessLanguage(_:)`；`withLanguage` 全程不持锁，避免重入死锁。
2. **应用层资源与路由（`app/Resources/*.xcstrings` + `AuraL10n.swift`）**
   - 按职责拆分为 3 张 String Catalog（`Shell.xcstrings`、`Sheets.xcstrings`、`Controller.xcstrings`），统一采用 v1.0 JSON、`sourceLanguage: "zh-Hans"` 与显式 `zh-Hans`/`en` `translated` 种子词条，满足 XcodeGen 固化 `knownRegions = (Base, en, "zh-Hans")` 以及 `xcstringstool` 编译生成全部 6 个 `.lproj/*.strings` 产物。
   - `AuraL10n` 仅从 `AuraLocalizationContext.currentLanguage` 读取当前语言，绝不引用 `CursorController.shared`，避免 `CursorController.init()` 期间发生静态单例重入死锁。
   - 使用 `NSLock` 保护 `[ResolvedAuraLanguage: Bundle]` 缓存，按 `language.lprojName` 查找并缓存对应 `.lproj` 子 `Bundle`；若某词条在目标语言缺失，按「目标 `.lproj` → `zh-Hans.lproj` → `Bundle.main` → key」链式回退。
   - 格式化入口严格分离「无参查询」与「至少 1 个可变参数查询」（避免含字面 `%` 的静态文案误入 `String(format:)`），并统一通过 `String(format: template, locale: language.locale, arguments: normalizedArgs)` 显式传递 `Locale` 与 64 位整数归一化（精确匹配 `Int`/`UInt` 转为 `Int64`/`UInt64`，不触发 `NSNumber` 隐式桥接），确保与 `%lld` 占位符 64 位安全兼容。
3. **控制器与视图接入（`CursorController+Localization.swift`、`AuraCursorApp.swift`、`AuraDesignTokens.swift`）**
   - `CursorController.init()` 在加载 `preferences` 后立即调用 `syncLocalizationContext()`（仅新增 1 行，保持文件最小改动边界）。
   - `CursorController+Localization.swift` 提供 `resolvedLanguage`、`effectiveLocale`、`syncLocalizationContext()` 与 `setAppLanguage(_:)`；切换语言时先更新 `AuraLocalizationContext.setProcessLanguage(_:)`，再更新并持久化 `preferences.appLanguage`（使同步订阅者与 SwiftUI 重绘均立即看到新语言），随后刷新 `loginItemManager` 并重算 `healthState`。
   - `AuraCursorApp` 为主窗口 `ContentView()` 与菜单栏 `MenuBarView()` 同步注入 `.environment(\.locale, controller.effectiveLocale)` 并本地化菜单栏无障碍标签；`AuraBannerCard` 声明 `@Environment(\.locale)` 并在 `body` 中建立读取依赖以响应语言切换，同时本地化关闭按钮提示。

## Constraints & Trade-offs
- **严格隔离边界**：为避免与并行英文 README 轨道和后续波次冲突，本波仅修改白名单内 15 个目标路径；`CursorController.swift` 严守仅在 `init` 新增 1 行的约束，因此 `private(set) var crashRecoveryNotice` 的即时重刷推迟至第二波本地化 `CursorController.swift` 时解锁接入。
- **零网络与零 TCC 红线**：所有本地化资源均在编译期离线打包至应用 Bundle 内，不引入任何网络请求、外部依赖或系统敏感权限 API。
