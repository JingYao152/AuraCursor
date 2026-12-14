## 1. OpenSpec 规范与基线核验

- [x] 1.1 编写 `openspec/changes/localize-core-domain-and-errors/` 的 `proposal.md`、`design.md`、`tasks.md` 与 `specs/i18n-core-domain-and-errors/spec.md` 并通过 `openspec validate localize-core-domain-and-errors --strict`
- [x] 1.2 核验 `UserPreferences.swift` 中 `AuraLocalizationContext` 接口与默认 `.zhHans` 行为，确认独占可写文件边界内不含任何禁止改动文件

## 2. 领域模型与动态预设双语化

- [x] 2.1 修改 `BuiltinStarterPacks.swift`：缓存轻/暗两套 SVG 原始字节为私有静态常量，并将 `light`、`dark`、`all` 改为计算属性 `static var` 以动态本地化 `schemeName` 与 `subtitle`（`id` / `name` / 像素字节保持不变）
- [x] 2.2 修改 `CursorVisualEffect.swift`：将 `tintPresets` 与 `stylePresets` 改为计算属性 `static var`，本地化预设名称与副标题（`id` / `hex` / 视觉效果参数保持不变）
- [x] 2.3 修改 `AppCursorRule.swift`：本地化 `AppRuleActionMode.displayName` 与 `AppCursorRule.actionSummary`，将 `AppCursorRulePreset.recommended` 改为计算属性 `static var` 并本地化分类（`id` / `bundleIdentifier` / `appName` / `defaultMode` 保持不变）
- [x] 2.4 修改 `CursorRole.swift`：为全部 17 个光标角色实现 `displayName`、`shortBadgeName`、`applyActionTitle`、`restoreActionTitle` 中英文映射
- [x] 2.5 修改 `AccessibilityPointerDetector.swift`：为辅助功能指针冲突提示 `summaryMessage` 提供完整中英文映射

## 3. 9 种格式解析器、导入器与底层引擎错误双语化

- [x] 3.1 本地化核心二进制与矢量/媒体解析器错误与摘要：`CurFile.swift`、`AniFile.swift`、`CapeFile.swift`、`MediaCursorConverter.swift`、`XcursorFile.swift`、`SvgFile.swift`（严禁拼接 `NSError.localizedDescription` 或触及静态红线 API）
- [x] 3.2 本地化主题包与压缩包导入链路错误与警告：`InfParser.swift`、`FolderPackImporter.swift`、`ZipArchiveReader.swift`、`ZipPackImporter.swift`（含默认方案名、跳过原因与回退错误）
- [x] 3.3 本地化 `spike/Sources/AuraSpike/CursorEngine.swift`：`#if canImport(AuraCursorCore)` 兼容 SwiftPM 与 Xcode 目标，为 `SpikeError` 补充 `LocalizedError` 并将引擎所有运行时错误与状态文案双语化

## 4. 回归测试、静态红线检查与独立代码审查

- [x] 4.1 新建 `spike/Tests/AuraCursorCoreTests/LocalizationTests.swift`：使用 `AuraLocalizationContext.withLanguage(.en)` 与 `withLanguage(.zhHans)` 全面断言全部 17 个角色、7 组染色与 6 套视觉预设、5 条推荐应用规则、2 套内置入门包、指针冲突提示及 9 种格式负向解析错误在英文态零中文残留、中文态零英文回退
- [x] 4.2 在 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` 下通过 `swift test --disable-sandbox`（既有 111 项 + 新增双语测试 100% 通过）、`swift build --disable-sandbox`、`xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build` 及 `./scripts/preflight-release.sh --quick --skip-tests`
- [x] 4.3 派发独立只读代码审查 Subagent 复核 P0/P1/P2 问题，修复全部有效 P0/P1 与高价值 P2 并复跑完整验证矩阵
- [x] 4.4 执行 `openspec archive localize-core-domain-and-errors --yes`，提交独立 worktree 分支，按各 `lease_id` 释放协作板租约并回报 `done`
