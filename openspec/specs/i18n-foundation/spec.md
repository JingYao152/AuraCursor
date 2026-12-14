# i18n-foundation Specification

## Purpose
为 AuraCursor 建立中英双语国际化第一波基座规范，涵盖核心层语言偏好与双层线程安全本地化上下文、核心偏好/热键文案双语化、应用层 3 张 String Catalog（`.xcstrings`）打包配置、无单例死锁的 `.lproj` 子 `Bundle` 缓存与 64 位安全格式化路由，以及控制器语言同步与 SwiftUI 根视图 `Locale` 环境注入。

## Requirements

### Requirement: 核心层语言模型与纯函数系统语言解析
`AuraCursorCore` MUST 提供 `AuraLanguage`（`system`、`zhHans = "zh-Hans"`、`en = "en"`）与 `ResolvedAuraLanguage`（`zhHans = "zh-Hans"`、`en = "en"`）。`AuraLanguage` SHALL 暴露自明菜单标签（`跟随系统 (System)`、`简体中文`、`English`），其纯函数 `resolved(preferredLanguages:)` MUST 按序匹配首个受支持主语言子标签（`zh` → `.zhHans`、`en` → `.en`，未命中回退 `.en`），且 MUST NOT 依据地区子标签误判 `en-CN`。

#### Scenario: 按序匹配系统首选语言且不按地区码误判
- **WHEN** 调用 `AuraLanguage.system.resolved(preferredLanguages:)` 分别传入 `["zh-Hans-CN", "en-US"]`、`["en-CN", "zh-Hans-CN"]`、`["ja-JP", "zh-Hant-TW"]`、`["ja-JP"]` 与 `[]`
- **THEN** 返回结果依次为 `.zhHans`、`.en`、`.zhHans`、`.en` 与 `.en`

### Requirement: 偏好持久化向后兼容与双层本地化上下文
`AuraPreferences` MUST 新增 `appLanguage: AuraLanguage = .system` 字段，且 `init(from:)` 解码器 MUST 对缺省或非法的 `appLanguage` 字段安全回退 `.system`。`AuraLocalizationContext` MUST 采用 `Thread.current.threadDictionary` 线程局部覆盖优先与 `NSLock` 保护的进程级 `_processLanguage`（默认 `.zhHans`）双层机制，提供 `setProcessLanguage(_:)` 与 `withLanguage(_:operation:) rethrows`，且 MUST 通过 `defer` 还原局部覆盖、严禁持锁执行闭包。

#### Scenario: 旧版 JSON 解码兼容与多线程局部语言隔离
- **WHEN** 解码不含 `appLanguage` 的旧版 `AuraPreferences` JSON，并在多条并发线程中交替调用 `AuraLocalizationContext.withLanguage(.zhHans)` 与 `AuraLocalizationContext.withLanguage(.en)` 读取核心文案
- **THEN** 旧版 JSON 解码后的 `appLanguage` 等于 `.system`；各线程仅读取自身局部语言文案且互不污染进程级默认语言；退出闭包或抛出异常后局部覆盖均被精确恢复

### Requirement: 核心层既有用户可见文案中英双语化
`spike/Sources/AuraCursorCore/UserPreferences.swift` 内全部既有用户可见文案（`LibraryViewMode`、`LibraryFilterMode`、`GlobalHotkeyAction`、`GlobalHotkeyValidationError` 与 `SavedCursorScheme` 空名回退）MUST 根据 `AuraLocalizationContext.currentLanguage` 输出对应中英文案。

#### Scenario: 切换上下文语言后核心文案输出对应双语文本
- **WHEN** 分别在 `.zhHans` 与 `.en` 线程局部上下文中访问上述枚举文案及构造空名 `SavedCursorScheme`
- **THEN** `.zhHans` 输出既有简体中文文案（空名回退 `未命名方案`），`.en` 输出自然英文文案（空名回退 `Untitled Scheme`）且不含残留中文字符

### Requirement: 应用层 String Catalog 打包与 Bundle 缓存路由
`app/Info.plist` MUST 设 `CFBundleDevelopmentRegion` 为 `zh-Hans` 并声明 `CFBundleLocalizations = ["zh-Hans", "en"]`（保留 3 个 `$(...)` 版本占位符）；`app/project.yml` MUST 配置 `developmentLanguage: zh-Hans`、group 模式挂载 `Resources` 与 `STRING_CATALOG_GENERATE_SYMBOLS: NO`。`app/Resources/{Shell,Sheets,Controller}.xcstrings` MUST 为合法 v1.0 JSON 且各含显式 `zh-Hans`/`en` `translated` 种子词条，产出 `knownRegions = (Base, en, "zh-Hans")` 及 6 个 `.lproj/*.strings`。

#### Scenario: XcodeGen 固化区域与 Release 归档产出全部 6 个双语字符串表
- **WHEN** 在 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` 下执行 `xcodegen generate`、Debug 构建与 `./scripts/preflight-release.sh`
- **THEN** `app/AuraCursor.xcodeproj/project.pbxproj` 固化 `knownRegions = (Base, en, "zh-Hans")`，且 `dist/AuraCursor.app/Contents/Resources/{zh-Hans,en}.lproj/{Shell,Sheets,Controller}.strings` 全部非空生成

### Requirement: 零单例死锁本地化查询与 64 位安全格式化
`app/Sources/AuraL10n.swift` MUST 仅读取 `AuraLocalizationContext.currentLanguage`（严禁引用 `CursorController.shared`），缓存对应 `.lproj` 子 `Bundle`，并提供 `shell`、`sheets`、`controller` 查询与显式绑定 `Locale` 的 64 位安全格式化方法。

#### Scenario: 独立查询与带 Locale 格式化不触发单例重入
- **WHEN** 在 `CursorController` 初始化阶段或业务层调用 `AuraL10n.shell`、`sheets`、`controller` 查询及带参数格式化接口
- **THEN** 查询直接命中缓存的对应语言 `.lproj` 子 `Bundle` 并按生效 `Locale` 安全格式化 64 位参数，不依赖也不触发 `CursorController.shared` 初始化

### Requirement: 控制器语言同步与运行时刷新
`app/Sources/CursorController+Localization.swift` MUST 提供 `resolvedLanguage`、`effectiveLocale`、`syncLocalizationContext()` 与 `setAppLanguage(_:)`（持久化偏好、同步进程语言、刷新 `loginItemManager` 并重算 `healthState`）；`CursorController.swift` 仅在 `init` 加载 `preferences` 后新增 1 行 `syncLocalizationContext()`（`private(set) var crashRecoveryNotice` 重刷留待第二波解锁）。

#### Scenario: 启动初始化与切换语言同步核心上下文
- **WHEN** `CursorController` 启动加载 `preferences` 或调用 `setAppLanguage(_:)` 切换偏好语言
- **THEN** 核心层进程语言上下文与 `resolvedLanguage` 保持同步，`loginItemManager` 与 `healthState` 随语言变更重新刷新

### Requirement: SwiftUI 根视图 Locale 注入与基础控件本地化
`AuraCursorApp` MUST 同时向 `ContentView()` 与 `MenuBarView()` 注入 `.environment(\.locale, controller.effectiveLocale)` 并本地化菜单栏图标无障碍标签；`AuraDesignTokens.swift` 中的 `AuraBannerCard` MUST 声明 `@Environment(\.locale)` 并本地化横幅关闭按钮 `.help` 提示。

#### Scenario: 视图树响应语言环境注入并读取本地化文案
- **WHEN** `controller.effectiveLocale` 随应用语言切换发生变化
- **THEN** `ContentView()` 与 `MenuBarView()` 均接收新 `Locale`，菜单栏无障碍标签与 `AuraBannerCard` 关闭提示均从 `Shell.xcstrings` 读取对应语言文案
