# Tasks: 二级弹窗、控制器运行时消息本地化与崩溃提示实时重刷（Localize Sheets & Controller）

## 1. OpenSpec 规范与隔离准备
- [x] 基于 `main`（`8389193`）创建独立 worktree `/Volumes/数据/10-projects/AuraCursor-worktrees/i18n-sheets-controller`（分支 `gemini/feat/i18n-sheets-and-controller`），并在 `collab_board`（`project:AuraCursor`）锁定全部 18 条独占路径租约并记录 `lease_id`。
- [x] 编写 `openspec/changes/localize-sheets-and-controller/`（`proposal.md`、`design.md`、`tasks.md`、`specs/i18n-sheets-and-controller/spec.md`）并通过 `openspec validate localize-sheets-and-controller` 校验。

## 2. 解除中文硬编码业务判定与崩溃提示实时重刷闭环
- [x] 在 `app/Sources/CursorController.swift` 中为 `ImportResult` 增加 `isDuplicatePrompt: Bool = false` 替代 `last.message.hasPrefix("已存在相同内容")`，并新增独立 `activeBatchSourceKind`（`"zip"` / `"batch"`）替代 `activeBatchSourceBadge == "来自 ZIP"`。
- [x] 解锁 `CursorController.crashRecoveryNotice` 访问级别并在启动崩溃恢复处改用 `AuraL10n.controller("controller.crash_recovery.notice")`；在 `app/Sources/CursorController+Localization.swift` 的 `setAppLanguage(_:)` 中补齐非空 `crashRecoveryNotice` 即时重刷。

## 3. 6 个二级模态弹窗与 `Sheets.xcstrings` 双语化
- [x] 保留 `sheets.common.close` 种子词条，扩充 `app/Resources/Sheets.xcstrings` 覆盖 6 个模态弹窗的全部中英双语词条（显式 `zh-Hans` / `en` `translated`）。
- [x] 完成 `AppRulesSheet.swift`、`GlobalHotkeysSheet.swift`、`FirstLaunchDisclosureView.swift`、`HotspotCalibrationView.swift`、`ImportReportView.swift`、`SchemePickerSheet.swift` 全量双语化，并为 4 个纯值参数 Sheet（`FirstLaunchDisclosureView`、`HotspotCalibrationView`、`ImportReportView`、`SchemePickerSheet`）补充 `@Environment(\.locale) private var locale` 建立重绘依赖。

## 4. 控制器与登录项动态消息及 `Controller.xcstrings` 双语化
- [x] 保留并复用 `controller.crash_recovery.notice` 种子词条，扩充 `app/Resources/Controller.xcstrings` 覆盖全部控制器与登录项中英双语词条（坐标/尺寸/版本号用 `%@`，零静态红线 API 词）。
- [x] 完成 `CursorController.swift`、`CursorController+Preferences.swift`、`CursorController+Cape.swift`、`CursorController+Xcursor.swift`、`CursorController+Diagnostics.swift`、`CursorController+AppRules.swift` 与 `LoginItemManager.swift` 全量双语化。

## 5. 构建验证、独立审查与归档收尾
- [x] 设置 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`，运行 `cd app && xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build` 与 `cd .. && ./scripts/preflight-release.sh --quick`，确认 `project.pbxproj` 零改动且两张 `.xcstrings` 合法编译产出中英双语表。
- [x] 派发独立只读 Gemini Task Subagent 审查 P0/P1/P2 问题并修复全部有效 P0/P1 后复测全绿。
- [x] 运行 `openspec archive localize-sheets-and-controller --yes` 归档规范，提交变更至 worktree 分支（严禁修改主仓库或 merge 回 `main`），按 `lease_id` 逐条释放租约并在 `collab_board` 回报 `done`。
