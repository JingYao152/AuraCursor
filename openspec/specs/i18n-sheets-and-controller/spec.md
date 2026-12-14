# i18n-sheets-and-controller Specification

## Purpose
规范 AuraCursor 全部 6 个二级模态弹窗（`Sheets.xcstrings`）与控制器/登录项运行时反馈消息（`Controller.xcstrings`）的中英双语本地化行为，解除业务逻辑对中文 UI 字符串的耦合，并确保崩溃恢复横幅在切换语言时实时重刷。

## Requirements

### Requirement: 语言无关的重复导入判定与批次来源标识
`CursorController.swift` 中的 `ImportResult` MUST 提供 `isDuplicatePrompt: Bool` 字段（默认 `false`），`removeDuplicateNotice(for:)` MUST 依据 `isDuplicatePrompt` 判定是否移除重复提示，严禁依赖中文文案前缀。`CursorController` MUST 维护独立于展示文案的 `activeBatchSourceKind`（`"zip"` / `"batch"`）供诊断日志使用，严禁通过比对本地化徽章文本判断来源。

#### Scenario: 英文模式下移除重复提示与记录 ZIP 批次来源均保持准确
- **WHEN** 应用处于英文语言模式，用户导入重复单文件后选择保留现有条目或导入副本，以及导入包含有效光标的 `.zip` 压缩包
- **THEN** `removeDuplicateNotice(for:)` 通过 `isDuplicatePrompt == true` 准确移除对应重复提示条目；`finishActiveBatchImport()` 通过 `activeBatchSourceKind` 稳定记录 `sourceKind == "zip"` 而非误退化为 `"batch"`

### Requirement: 崩溃恢复横幅访问解锁与语言切换实时重刷
`CursorController.crashRecoveryNotice` MUST 允许同模块扩展写入，并在启动检测到异常退出恢复后通过 `AuraL10n.controller("controller.crash_recovery.notice")` 赋值。`CursorController+Localization.swift` 的 `setAppLanguage(_:)` MUST 在生效语言变更且 `crashRecoveryNotice != nil` 时，立即以 `AuraL10n.controller("controller.crash_recovery.notice")` 重刷该横幅文案。

#### Scenario: 崩溃恢复横幅展示期间切换应用语言立即更新文案
- **WHEN** 应用启动后存在非空 `crashRecoveryNotice`，用户调用 `setAppLanguage(_:)` 在简体中文与英文间切换
- **THEN** `crashRecoveryNotice` 立即更新为目标语言的 `controller.crash_recovery.notice` 译文，并与 `loginItemManager` 状态及 `healthState` 同步完成刷新

### Requirement: 六个二级模态弹窗全量双语化与纯值视图 Locale 响应式重绘
`app/Resources/Sheets.xcstrings` MUST 保留 `sheets.common.close` 种子词条，并为 6 个二级弹窗（`AppRulesSheet`、`GlobalHotkeysSheet`、`FirstLaunchDisclosureView`、`HotspotCalibrationView`、`ImportReportView`、`SchemePickerSheet`）提供完整 `zh-Hans` / `en` 译文。4 个未直接观察 `CursorController` 的纯值参数视图 MUST 声明 `@Environment(\.locale) private var locale` 建立重绘依赖。

#### Scenario: 切换应用语言后全部二级模态弹窗输出对应双语文案且无硬编码中文残留
- **WHEN** 应用语言在简体中文与英文之间切换并展示上述 6 个二级弹窗中的任意一个
- **THEN** 所有标题、副标题、按钮、空态提示、状态徽章、热键录制反馈、校准坐标说明与无障碍标签均从 `Sheets.xcstrings` 读取对应语言译文，且 4 个纯值参数视图在 `locale` 变更时立即重绘

### Requirement: 控制器与登录项动态消息全量双语化
`app/Resources/Controller.xcstrings` MUST 保留并复用 `controller.crash_recovery.notice` 种子词条，覆盖 `CursorController*.swift` 与 `LoginItemManager.swift` 中全部引擎健康短标签/提示、多倍率徽章、打开/保存面板标题与说明，以及应用、恢复、导入、方案、热键、批量调色与登录自启反馈和错误文案。

#### Scenario: 控制器与登录项在双语环境下均通过 Controller.xcstrings 输出完整译文
- **WHEN** 在简体中文或英文模式下触发引擎自检、登录自启状态刷新、单文件或批量导入、应用/恢复光标、方案保存切换、热键绑定、批量调色或 `.cape`/诊断包导出
- **THEN** 所有用户可见短标签、徽章、面板标题与状态/错误反馈均从 `Controller.xcstrings` 读取对应语言译文，不含硬编码中文残留

### Requirement: 格式化安全与离线零红线合规
非计数数字（像素坐标、画布或光标尺寸、macOS 版本号）MUST 转为 `String` 并通过 `%@` 格式化以避免 `Locale` 千位分隔符污染；计数类占位符 MUST 使用 `%lld` 并确保英文单复数自然。全部 Swift 源文件与 `.xcstrings` 中英文文案 MUST NOT 包含 `CGEventTap`、`URLSession` 等静态红线 API 词。

#### Scenario: 格式化输出无千位分隔符污染且通过离线静态门禁
- **WHEN** 在 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` 环境下编译 Debug 构建并运行 `./scripts/preflight-release.sh --quick`
- **THEN** Debug 构建与 `--quick` 预检全部通过，`app/AuraCursor.xcodeproj/project.pbxproj` 保持零改动，所有非计数数值均不产生千位分隔符，且静态红线扫描零命中
