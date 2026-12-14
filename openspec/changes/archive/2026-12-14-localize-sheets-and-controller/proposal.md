# Proposal: 二级弹窗、控制器运行时消息本地化与崩溃提示实时重刷（Localize Sheets & Controller）

## Background
第一波国际化基座（`add-i18n-foundation`）已在 `main`（`8389193`）落地语言模型、双层线程安全 `AuraLocalizationContext`、3 张 String Catalog（`Shell.xcstrings`、`Sheets.xcstrings`、`Controller.xcstrings`）以及零单例死锁的 `AuraL10n` 路由。然而当前 6 个二级模态弹窗视图、控制器全部运行时状态/错误/反馈消息与登录项状态文案仍为硬编码简体中文；同时存在两处遗留的中文硬编码业务判定（`ImportResult` 重复提示依赖 `hasPrefix("已存在相同内容")`、`finishActiveBatchImport` 诊断来源依赖 `activeBatchSourceBadge == "来自 ZIP"`），且 `crashRecoveryNotice` 因第一波隔离约束仍为 `private(set)` 而未接入 `setAppLanguage(_:)` 的实时重刷闭环。为与第二波其余并行轨道（核心层、主窗口与菜单栏）保持零冲突，需在独立 worktree 中落地变更 `localize-sheets-and-controller`。

## Goals
1. **解除中文硬编码业务判定与补齐崩溃提示实时重刷**：
   - 在 `CursorController.swift` 中为 `ImportResult` 增加 `isDuplicatePrompt: Bool = false`，替代 `removeDuplicateNotice(for:)` 中基于 `last.message.hasPrefix("已存在相同内容")` 的字符串前缀判定。
   - 新增独立语言无关来源类型 `activeBatchSourceKind`（`"zip"` / `"batch"`），替代 `finishActiveBatchImport()` 中基于 `activeBatchSourceBadge == "来自 ZIP"` 的诊断来源判定。
   - 解锁 `CursorController.crashRecoveryNotice` 的 `private(set)` 访问级别（改为内部可写），启动崩溃恢复时改用 `AuraL10n.controller("controller.crash_recovery.notice")`；并在 `CursorController+Localization.swift` 的 `setAppLanguage(_:)` 中补齐：当语言切换且 `crashRecoveryNotice != nil` 时，立即以 `AuraL10n.controller("controller.crash_recovery.notice")` 重刷横幅文案。
2. **6 个模态弹窗视图全量双语化（`Sheets.xcstrings`）**：
   - 保留 `sheets.common.close` 种子词条，补齐 `AppRulesSheet`、`GlobalHotkeysSheet`、`FirstLaunchDisclosureView`、`HotspotCalibrationView`、`ImportReportView`、`SchemePickerSheet` 全部标题、副标题、按钮、占位符、无障碍标签、悬浮提示与状态文案的中英双语词条。
   - 为未直接观察 `CursorController` 的 4 个纯值参数视图（`FirstLaunchDisclosureView`、`HotspotCalibrationView`、`ImportReportView`、`SchemePickerSheet`）补充 `@Environment(\.locale) private var locale` 并在 `body` 中建立读取依赖，确保切换语言时无需重开弹窗即可即时重绘。
3. **控制器与登录项动态消息全量双语化（`Controller.xcstrings`）**：
   - 保留并复用 `controller.crash_recovery.notice` 种子词条，完成 `CursorController.swift`、`CursorController+Preferences.swift`、`CursorController+Cape.swift`、`CursorController+Xcursor.swift`、`CursorController+Diagnostics.swift`、`CursorController+AppRules.swift` 与 `LoginItemManager.swift` 中全部引擎健康短标签/提示、多倍率徽章、打开/保存面板标题与说明、应用/恢复/导入/方案/热键/批量调色/登录自启反馈及错误文案的双语化。
   - 严格遵循非计数数字（像素坐标、画布/光标尺寸、macOS 版本号）转字符串后以 `%@` 格式化，避免 `Locale` 引入千位分隔符；英文文案与代码注释严禁出现 `CGEventTap`、`URLSession` 等静态红线 API 词。

## Non-Goals
- 严禁修改 `app/Resources/Shell.xcstrings`、主窗口与菜单栏 6 个视图（`ContentView`、`MenuBarView`、`CursorInspectorBar`、`LibrarySidebarView`、`CursorPlaygroundView`、`FeedbackBannersStack`）、`app/project.yml`、`app/AuraCursor.xcodeproj/**`、`spike/**` 及任何未列入独占白名单的文件。
- 不修改主仓库目录，不直接 merge 回 `main`。
