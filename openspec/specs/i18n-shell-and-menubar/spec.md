# i18n-shell-and-menubar Specification

## Purpose
定义 AuraCursor 主窗口工作台与菜单栏 6 个核心 SwiftUI 视图（`ContentView`、`MenuBarView`、`CursorInspectorBar`、`LibrarySidebarView`、`CursorPlaygroundView`、`FeedbackBannersStack`）的中英文双语本地化、`app/Resources/Shell.xcstrings` 词条与格式化约定、双端语言切换器、子视图 locale 重绘依赖以及英文窄窗防截断排版规范。

## Requirements

### Requirement: Shell String Catalog 完整性与安全格式化约定
`app/Resources/Shell.xcstrings` MUST 完整保留第一波种子词条 `shell.banner.dismiss` 与 `shell.menubar.accessibility_label`，并为 6 个主工作台与菜单栏核心视图（`ContentView`、`MenuBarView`、`CursorInspectorBar`、`LibrarySidebarView`、`CursorPlaygroundView`、`FeedbackBannersStack`）的全部新增键提供合法 v1.0 JSON、`extractionState: "manual"` 及显式 `zh-Hans` / `en` `translated` `stringUnit`。所有像素尺寸、逻辑 `pt` 尺寸、热点坐标、靶心偏移与位深等非计数数字 MUST 先转为 `String` 并通过 `%@` 占位符格式化（严禁使用 `%lld` 引入千位分隔符）；计数词条 MUST 使用 `%lld` 并在英文存在单复数差异时提供独立单复数键。

#### Scenario: 种子词条保留与双语字符串表无遗漏编译
- **WHEN** 在 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` 下校验 `app/Resources/Shell.xcstrings` 并编译 `AuraCursor` Debug 目标
- **THEN** `shell.banner.dismiss` 与 `shell.menubar.accessibility_label` 完整存在，所有键同时具备 `zh-Hans` 与 `en` 译文，编译产物 `zh-Hans.lproj/Shell.strings` 与 `en.lproj/Shell.strings` 均可被 `plutil -lint` 解析通过且无缺失键

### Requirement: 6 个核心壳层视图全量本地化
`ContentView`、`MenuBarView`、`CursorInspectorBar`、`LibrarySidebarView`、`CursorPlaygroundView` 与 `FeedbackBannersStack` 内的全部用户可见文本、按钮、菜单项、`.help` 悬浮提示、`.alert` / `.confirmationDialog` 弹窗、列表连接符及 `.accessibilityLabel` MUST 通过 `AuraL10n.shell(...)` 读取对应语言的本地化文案，不得保留面向用户的硬编码中文文案。

#### Scenario: 中英文环境下主窗口与菜单栏文案一致切换
- **WHEN** 应用语言分别设置为 `.zhHans` 与 `.en` 并渲染上述 6 个视图
- **THEN** 所有标题、按钮、空态提示、告警弹窗、悬浮提示与无障碍标签均输出对应目标语言文案；英文界面下除语言切换器的自明语言名外，不出现未迁移的中文壳层文案

### Requirement: 主窗口与菜单栏双端语言切换器
`ContentView.swift` 工具栏「生命周期与安全」菜单与 `MenuBarView.swift` MUST 双端接入语言切换子菜单。该子菜单标题 SHALL 具备双语自明性（`语言 / Language` / `Language / 语言`），遍历 `AuraLanguage.allCases`，以 `language.menuDisplayName` 展示每个语言选项并原生勾选当前 `controller.preferences.appLanguage`，用户选择任一语言项时 MUST 调用 `controller.setAppLanguage(language)`。

#### Scenario: 从主窗口工具栏或菜单栏切换语言并同步勾选状态
- **WHEN** 用户在主窗口工具栏「生命周期与安全」菜单或顶部菜单栏的语言切换子菜单中选择 `English`、`简体中文` 或 `跟随系统 (System)`
- **THEN** 调用 `controller.setAppLanguage(_:)` 更新并持久化偏好，双端语言子菜单均准确勾选当前 `controller.preferences.appLanguage`，主窗口与菜单栏即时切换为目标语言文案

### Requirement: 稳定背景枚举标识、子视图 Locale 重绘依赖与英文紧凑排版
`CursorPlaygroundView.swift` 中的 `PlaygroundBackdrop` MUST 使用稳定英文 `rawValue`（`light`、`dark`、`checkerboard`）并提供本地化 `displayName` 属性。`CursorPlaygroundView`、`TargetBullseyeView` 等未直接观察 `controller` 的子视图 MUST 声明 `@Environment(\.locale) private var locale` 并在 `body` 中建立读取依赖。工具栏状态胶囊、试玩舞台背景分段器、检查器外观着色行与操作按钮组以及菜单栏项 MUST 保持英文排版紧凑不截断（在 `780×540` 最小窗口下关键按钮与控件完整可读）。

#### Scenario: 切换语言后无 controller 观察者的子视图即时重绘且英文控件不裁切
- **WHEN** 用户在打开试玩舞台与靶心测试区状态下切换应用语言，并将主窗口缩放至 `780×540` 最小尺寸
- **THEN** `PlaygroundBackdrop.rawValue` 始终为 `light`/`dark`/`checkerboard`，`CursorPlaygroundView` 与 `TargetBullseyeView` 立即刷新为目标语言文案，工具栏状态胶囊、背景分段控件与底部检查器主要按钮均保持紧凑完整显示且无文本截断

### Requirement: 严格文件边界与工程文件零改动
本波变更 MUST 严守独占可写白名单（仅修改 `openspec/changes/localize-shell-and-menubar/**`、`openspec/specs/i18n-shell-and-menubar/spec.md`、`app/Resources/Shell.xcstrings` 及上述 6 个 Swift 视图文件），MUST NOT 触碰 `app/project.yml`、`app/AuraCursor.xcodeproj/project.pbxproj`、`Sheets.xcstrings`、`Controller.xcstrings`、二级 Sheet、`CursorController*.swift` 或 `spike/**`。

#### Scenario: 校验变更集边界与工程零污染
- **WHEN** 运行 `git diff --name-only`、`xcodebuild Debug` 与 `./scripts/preflight-release.sh --quick`
- **THEN** 所有变更文件严格位于独占白名单内，`app/AuraCursor.xcodeproj/project.pbxproj` 零改动，Debug 构建与快速预检全部通过
