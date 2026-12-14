# Tasks: 中英双语国际化基座（Bilingual i18n Foundation）

## 1. OpenSpec 规范与隔离准备
- [x] 基于 `main`（`dd7ed28`）创建独立 worktree `/Volumes/数据/10-projects/AuraCursor-worktrees/i18n-foundation`（分支 `gemini/feat/i18n-foundation`），并在 `collab_board`（`project:AuraCursor`）锁定全部独占路径租约。
- [x] 编写 `openspec/changes/add-i18n-foundation/`（`proposal.md`、`design.md`、`tasks.md`、`specs/i18n-foundation/spec.md`）并通过 `openspec validate add-i18n-foundation` 校验。

## 2. 核心层语言模型、双层上下文与单元测试
- [x] 在 `spike/Sources/AuraCursorCore/UserPreferences.swift` 新增 `AuraLanguage`、`ResolvedAuraLanguage`、纯函数 `resolved(preferredLanguages:)` 与线程/进程双层 `AuraLocalizationContext`（`Thread.current.threadDictionary` 局部覆盖优先 + `NSLock` 进程级默认，严禁持锁执行闭包）。
- [x] 在 `AuraPreferences` 新增向后兼容字段 `appLanguage: AuraLanguage = .system`（旧版 JSON 缺省/非法值均回退 `.system`）。
- [x] 将 `UserPreferences.swift` 内全部既有用户可见中文文案（`LibraryViewMode`、`LibraryFilterMode`、`GlobalHotkeyAction`、`GlobalHotkeyValidationError`、`SavedCursorScheme` 空名回退）完成中英双语化。
- [x] 在 `spike/Tests/AuraCursorCoreTests/PreferencesAndSchemesTests.swift` 补充语言解析（`zh-Hans-CN`、`en-CN`、`ja-JP`、多语言顺位匹配与空列表回退）、`AuraPreferences` 旧版 JSON 向后兼容、核心文案双语输出与并发线程局部语言隔离单测。

## 3. 应用层 String Catalog、本地化路由与视图接入
- [x] 更新 `app/Info.plist`（`CFBundleDevelopmentRegion = zh-Hans`、`CFBundleLocalizations = [zh-Hans, en]`，保留 3 个 `$(...)` 版本占位符）与 `app/project.yml`（`developmentLanguage: zh-Hans`、group 模式挂载 `Resources`、`STRING_CATALOG_GENERATE_SYMBOLS: NO`）。
- [x] 创建合法 v1.0 的 `app/Resources/{Shell,Sheets,Controller}.xcstrings`（`sourceLanguage: "zh-Hans"`，每张表均预置显式 `zh-Hans` + `en` `translated` 种子词条，其中 `Shell.xcstrings` 收录菜单栏无障碍标签与横幅关闭提示）。
- [x] 新建 `app/Sources/AuraL10n.swift`（仅读取 `AuraLocalizationContext.currentLanguage`、缓存 `.lproj` 子 `Bundle`、提供 `shell`/`sheets`/`controller` 查询与带 `Locale` 的 64 位安全格式化方法）。
- [x] 新建 `app/Sources/CursorController+Localization.swift`（`resolvedLanguage`、`effectiveLocale`、`syncLocalizationContext()`、`setAppLanguage(_:)`），并在 `app/Sources/CursorController.swift` 的 `init` 中 `preferences = preferencesStore.load()` 下一行添加 `syncLocalizationContext()`（严禁改动该文件其他行）。
- [x] 更新 `app/Sources/AuraCursorApp.swift`（为 `ContentView()` 与 `MenuBarView()` 同步注入 `.environment(\.locale, controller.effectiveLocale)` 并本地化无障碍标签）与 `app/Sources/AuraDesignTokens.swift`（`AuraBannerCard` 声明 `@Environment(\.locale)` 并本地化 `.help`）。

## 4. 全量验证、独立审查与归档收尾
- [x] 设置 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`，运行 `cd spike && swift test --disable-sandbox`、`cd ../app && xcodegen generate && xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build` 与 `cd .. && ./scripts/preflight-release.sh`，核实 `project.pbxproj` 的 `knownRegions = (Base, en, "zh-Hans")` 以及 `dist/AuraCursor.app/Contents/Resources/{zh-Hans,en}.lproj/{Shell,Sheets,Controller}.strings` 全部产出，随后清理 `dist/`。
- [x] 派发独立只读 Gemini Task Subagent 审查 P0/P1/P2 问题并修复全部有效 P0/P1 后复测全绿。
- [x] 运行 `openspec archive add-i18n-foundation --yes` 归档规范，提交变更至 worktree 分支（严禁修改主仓库或 merge 回 `main`），释放 `collab_board` 租约并回报 `done`。
