# Design: 二级弹窗、控制器运行时消息本地化与崩溃提示实时重刷（Localize Sheets & Controller）

## Architecture Overview

本变更基于 Wave 1 提供的 `AuraL10n`（`.sheets` / `.controller` 分表缓存查询与带 `Locale` 的 64 位安全格式化）与 `AuraLocalizationContext`，按「业务状态解耦 + 弹窗表 `Sheets.xcstrings` + 控制器表 `Controller.xcstrings`」三部分完成双语迁移：

1. **语言无关的业务判定与崩溃横幅实时重刷**
   - **`ImportResult.isDuplicatePrompt`**：在 `ImportResult` 中新增 `let isDuplicatePrompt: Bool` 及显式初始化器（默认 `isDuplicatePrompt: Bool = false`），仅在单文件重复弹窗提示处传入 `isDuplicatePrompt: true`。`Array<ImportResult>.removeDuplicateNotice(for:)` 改为检查 `last.fileName == fileName && last.isDuplicatePrompt`，彻底消除中文前缀耦合。
   - **`activeBatchSourceKind` 与 `activeBatchRecordedSources`**：在 `CursorController` 内定义 `enum BatchSourceKind: String { case batch = "batch"; case zip = "zip" }` 与 `enum BatchRecordedSource: Hashable { case zip, cape, xcursor, folder, singleFile }`，通过 `activeBatchRecordedSources: Set<BatchRecordedSource>` 与 `recordActiveBatchSource(_:)` 统一收口推导 `activeBatchSourceKind` 和 `activeBatchSourceBadge`（仅在纯 ZIP / `.cape` / Xcursor 批次下保留对应来源徽章，混合批次或含文件夹/单文件时归并为 `.batch` 且清空单一来源徽章；多方案 ZIP 在确认前不写入来源，避免用户取消时串味）。`finishActiveBatchImport()` 直接向 `diagnosticLogger` 写入 `activeBatchSourceKind.rawValue`，避免因 `activeBatchSourceBadge` 本地化后导致诊断日志失真。
   - **`crashRecoveryNotice` 实时重刷闭环**：将 `CursorController.crashRecoveryNotice` 从 `@Published private(set) var` 调整为 `@Published var`；启动崩溃恢复时通过 `AuraL10n.controller("controller.crash_recovery.notice")` 赋值；在 `CursorController+Localization.swift` 的 `setAppLanguage(_:)` 中，当 `processLanguageChanged` 为 `true` 且 `crashRecoveryNotice != nil` 时，立即重新赋值为 `AuraL10n.controller("controller.crash_recovery.notice")`，并与 `loginItemManager.refreshStatus`、`runHealthCheck()` 一同完成全部持久化状态横幅的语言刷新。

2. **6 个二级弹窗本地化与纯值视图 `Locale` 响应式重绘（`Sheets.xcstrings`）**
   - 保留 `sheets.common.close` 种子词条，按模块前缀 `sheets.common.*`、`sheets.app_rules.*`、`sheets.hotkeys.*`、`sheets.disclosure.*`、`sheets.hotspot.*`、`sheets.import_report.*`、`sheets.scheme_picker.*` 组织 v1.0 String Catalog，确保每个词条均显式包含 `zh-Hans` 与 `en` 两条 `state: "translated"` 译文。
   - 4 个未直接观察 `CursorController` 的纯值参数视图（`FirstLaunchDisclosureView`、`HotspotCalibrationView`、`ImportReportView`、`SchemePickerSheet`）及 `AppRulesSheet`、`GlobalHotkeysSheet` 统一声明 `@Environment(\.locale) private var locale` 并在 `body` 首行执行 `let _ = locale`，建立 SwiftUI 环境订阅依赖，确保语言切换瞬间立即重绘。
   - `HotspotCalibrationView` 将 `defaultResetNotice` 改为轻量枚举状态（越界归中 / 恢复默认），`GlobalHotkeysSheet` 将 `HotkeyRecorderSession.feedback` 改为结构化枚举 `HotkeyRecorderFeedback`（并在切换语言时清理控制器侧缓存错误），在渲染时根据当前 `locale` 实时格式化文本（坐标与画布尺寸均转 `String` 后以 `%@` 格式化，杜绝千位分隔符）。

3. **控制器与登录项运行时消息本地化（`Controller.xcstrings`）**
   - 保留并复用 `controller.crash_recovery.notice` 种子词条，按模块前缀 `controller.separator.*`、`controller.multiscale.*`、`controller.health.*`、`controller.login_item.*`、`controller.import.*`、`controller.apply.*`、`controller.lifecycle.*`、`controller.hotkeys.*`、`controller.scheme.*`、`controller.visual_effect.*`、`controller.cape.*`、`controller.xcursor.*`、`controller.diagnostics.*`、`controller.app_rules.*` 组织全部动态文案。
   - **格式化与自然复数规范**：
     - 像素尺寸（`width`/`height`/`logicalSize`）、热点坐标与 macOS 版本号（`major.minor` / `major`）一律转为 `String` 并通过 `%@` 注入，防止 `String(format:locale:)` 对非计数数字插入千位分隔符；
     - 计数类占位符统一使用 `%lld`（多参数调序时使用 `%1$@` / `%2$lld` 位置占位符），并对英文单复数差异明显的计数句式拆分 `.one` / `.other` 词条，保证中英文均自然地道；
     - 列表连接符与分句连接符通过 `controller.separator.list`（`、` / `, `）、`controller.separator.clause`（`；` / `; `）、`controller.separator.sentence_join`（`；` / `. `）、`controller.separator.comma`（`，` / `, `）本地化，杜绝英文句子混入中文顿号、中文句号或分号后大写首字母问题。
   - **静态红线与脱敏安全**：
     - 所有新增 Swift 代码与 `.xcstrings` 中英文文案均不含 `URLSession`、`CGEventTap`、`AXIsProcessTrusted`、`NSEvent.addGlobalMonitorForEvents` 等静态红线词；
     - 系统生命周期事件（睡眠唤醒 / 显示器配置变化）改为内部枚举，日志字段保留稳定英文标识，用户可见提示走 `AuraL10n.controller(...)`。

## Constraints & Trade-offs
- **严格隔离边界**：仅触碰独占白名单中的 14 个 Swift 源文件、2 张 `.xcstrings` 及 OpenSpec 文档；不触碰 `app/project.yml`、`app/AuraCursor.xcodeproj/project.pbxproj`、`Shell.xcstrings`、主窗口/菜单栏 6 个视图及 `spike/**`。
- **与 Wave 2A 协作兼容**：`CursorRole.applyActionTitle` 等核心层属性由并行轨道 Wave 2A 负责双语化；控制器层在拼接可应用说明时使用独立本地化包装模板（中文 `可%@` / 英文 `Ready: %@`），无论核心层英文动词短语如何措辞均可自然衔接。
