# Design: 主窗口工作台、菜单栏本地化与双端语言切换器（Localize Shell & MenuBar）

## Architecture Overview

本波变更严格复用第一波 `add-i18n-foundation` 建立的 `AuraL10n.shell(...)` 查表/格式化路由与 `Shell.xcstrings` 分表，采用「统一键域 + 稳定枚举标识 + 响应式 Locale 重绘 + 紧凑双语排版」设计：

1. **String Catalog 键命名与格式化规范（`app/Resources/Shell.xcstrings`）**
   - 完整保留 `shell.banner.dismiss` 与 `shell.menubar.accessibility_label` 两条种子词条，按模块前缀组织新增键：`shell.common.*`、`shell.action.*`、`shell.menu.*`、`shell.role.*`、`shell.toolbar.*`、`shell.status.*`、`shell.scheme_menu.*`、`shell.lifecycle.*`、`shell.alert.*`、`shell.dialog.*`、`shell.empty_stage.*`、`shell.drop_overlay.*`、`shell.menubar.*`、`shell.inspector.*`、`shell.sidebar.*`、`shell.playground.*`、`shell.bullseye.*`、`shell.banner.*`。
   - 每条词条均声明 `"extractionState": "manual"` 与显式 `zh-Hans` / `en` `"state": "translated"`，确保编译产物 `{zh-Hans,en}.lproj/Shell.strings` 零遗漏。
   - 严格区分静态查表 `AuraL10n.shell("key")` 与带参数格式化 `AuraL10n.shell("key", arg...)`：
     - 非计数数值（像素宽/高、逻辑 `pt` 尺寸、热点坐标 `(x, y)`、偏移量 `(dx, dy)`、`bpp` 位深、尺寸上下界）均先转为 `String` 并通过 `%@` 注入，避免 `Locale` 对 `>= 1000` 插入千位分隔符。
     - 计数数值使用 `%lld`（并由 `AuraL10n` 自动做 64 位整数归一化），英语单复数差异显式拆分为 `.one` / `.other` 键（例如 `1 role` vs `3 roles`、`1 cursor` vs `5 cursors`、`1 frame` vs `8 frames`），规避 `.stringsdict` 与 `String(format:locale:)` 交互差异。
     - 浮点倍率/时长显式转为 `Double` 传入 `%.1f×` / `%.2f×` / `%.2fs` / `%.2g×`，确保跨位宽安全。
     - 列表连接符单独本地化（`shell.common.list_separator`：`zh-Hans` 为 `、`，`en` 为 `, `）。

2. **双端语言切换器（`ContentView.swift` & `MenuBarView.swift`）**
   - 在 `ContentView.lifecycleMenu` 与 `MenuBarView` 中均插入 `Menu(AuraL10n.shell("shell.menu.language"))`，菜单标题双语自明（`语言 / Language` / `Language / 语言`），确保误切语言后仍可一眼定位切换入口。
   - 子菜单内部使用与仓库其他子菜单一致的原生 `Picker(..., selection: Binding<AuraLanguage>(get: { controller.preferences.appLanguage }, set: { controller.setAppLanguage($0) }))`（`.pickerStyle(.inline).labelsHidden()`），遍历 `AuraLanguage.allCases` 并展示 `Text(language.menuDisplayName).tag(language)`，自动渲染原生 macOS 勾选状态；点击即刻调用 `controller.setAppLanguage(language)` 同步进程上下文、持久化偏好并驱动 SwiftUI 视图树即时切换语言。

3. **稳定枚举标识与 Locale 重绘依赖**
   - `CursorPlaygroundView.swift` 中的 `PlaygroundBackdrop` 改为稳定英文 `rawValue`（`case light`, `case dark`, `case checkerboard`），新增计算属性 `displayName` 从 `Shell.xcstrings` 读取本地化显示名。
   - `CursorPlaygroundView` 与 `TargetBullseyeView` 不直接持有 `@ObservedObject controller`，因此均显式声明 `@Environment(\.locale) private var locale` 并在 `body` 中执行 `let _ = locale` 建立 SwiftUI 环境依赖（其他 4 个视图也统一补齐该声明，形成全视图树一致的重绘保障）。

4. **英文界面紧凑排版策略**
   - **工具栏状态胶囊（`ContentView.systemStatusCapsule`）**：英文文案采用简洁表达（`Cursors: Default`、`Default (Untested)`、`Engine Limited: Default`、`Rule: %@`、`Applied` / `%lld Roles Applied`），完整说明由 `.help(tooltip)` 承载。
   - **试玩舞台背景切换（`CursorPlaygroundView.stageHeaderBar`）**：移除可能裁切英文选项的硬编码 `.frame(width: 184)`，改为 `.frame(minWidth: 184)` + `.fixedSize(horizontal: true, vertical: false)`，并采用简洁英文 `Light` / `Dark` / `Checker`。
   - **底部检查器（`CursorInspectorBar`）**：在 `780×540` 最小窗口下保持 `visualEffectRow` 紧凑（`Tint`、`Original`、`Shadow`、`Presets`、`Batch`）并在 `actionRow` 中借助既有 `ViewThatFits` 与精简按钮文案（`Calibrate…`、`Apply (Center)`、`Apply Pack (%lld)`、`Restore All`）防止按钮组水平溢出或截断。
   - **侧边栏（`LibrarySidebarView` & `ContentView`）**：微调侧边栏最小/理想宽度（`min: 244, ideal: 272, max: 320`）以适配英文分段筛选器与状态徽章，同时为搜索清除按钮、分组方式切换按钮、热点告警图标与结果横幅关闭按钮补全本地化 `.accessibilityLabel` / `.help`。

## Constraints & Trade-offs
- **严格独占文件白名单**：绝不触碰 `project.yml`、`project.pbxproj`、`Sheets.xcstrings`、`Controller.xcstrings`、`CursorController*.swift`、二级 Sheet 与 `spike/**`；外部模型传入的文案（如 `CursorRole`、`CursorVisualEffect`、`LoginItemManager`、`CursorController` 通知）由同波次 2A/2C 轨道各自本地化，本轨道按其现有公开接口透明消费。
- **离线零红线**：全部本地化文案静态内嵌于 `Shell.xcstrings`，零网络调用、零 TCC API、零第三方依赖。
