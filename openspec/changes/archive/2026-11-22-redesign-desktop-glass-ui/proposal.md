## Why

AuraCursor 当前的桌面端界面（`app/Sources/ContentView.swift`）仅是一个单栏垂直表单原型，缺乏 macOS 原生桌面应用的视觉层次与空间秩序，也无法在应用系统光标前安全试玩指针效果。竞品调研显示，免费开源工具已覆盖基础格式导入，AuraCursor 需要通过 Apple 原生毛玻璃质感与“所见即所得”的实时光标试玩体验建立直观的产品辨识度，为后续作为独立 macOS 桌面端 App 发布奠定界面基础。

## What Changes

- **重构桌面端主窗口为 Apple 原生毛玻璃工作台**：将单栏 `ScrollView` 替换为 macOS 原生 `NavigationSplitView` 布局（左侧毛玻璃光标库边栏 + 中央实时试玩与预览舞台 + 底部/侧边检查器与操作栏），采用统一工具栏与隐藏标题栏风格。
- **建立双代系统原生材质适配层**：以 `MACOSX_DEPLOYMENT_TARGET = 15.0` 为基线，在 macOS 15 上使用 SwiftUI/AppKit 原生半透明材质（`.ultraThinMaterial` / `.thinMaterial` / `.containerBackground`），并在 macOS 26+ 上通过 `#available(macOS 26.0, *)` 渐进增强为原生 Liquid Glass（`.glassEffect` / `GlassEffectContainer` / `.buttonStyle(.glass)`）。
- **新增 Live Cursor Playground（实时光标试玩舞台）**：在主舞台内提供安全沙盒交互区，用户无需先替换系统全局光标，即可将鼠标移入舞台直接以真实 `NSCursor`（支持 `.cur` 静态与 `.ani` 逐帧动画）体验悬停、点击靶心、模拟按钮与文本区交互，并支持切换浅色/深色/棋盘格画布背景以检验边缘对比度。
- **升级热点校准交互体验**：在保留现有 `HotspotCalibrationView` 持久化契约的前提下，补充透明棋盘格底纹、像素网格、方向键 1px / Shift+10px 微调、恢复文件默认热点以及校准后即时靶心试点击。
- **完善桌面端库管理与状态反馈**：在边栏支持缩略图预览、当前已应用徽标、搜索过滤与安全移除库条目（不删除用户源文件），并将重复导入提示、错误反馈与系统应用/恢复状态收拢到原生横幅与工具栏状态胶囊中。
- **保持底层引擎与存储契约不变**：不修改 `CurParser`、`AniParser`、`CursorEngine` 的 CGS 注册逻辑，不改变 `~/Library/Application Support/AuraCursor/library/` 的存储格式与 SHA-256 去重语义。

## Capabilities

### New Capabilities
- `desktop-glass-shell`: macOS 原生毛玻璃桌面端主窗口架构、材质适配层（macOS 15 Material + macOS 26+ Liquid Glass）、全局拖拽导入、库边栏管理与系统应用状态栏。
- `live-cursor-playground`: 应用内实时光标试玩舞台，支持静态与动画光标的真实 `NSCursor` 沙盒预览、多背景画布切换、模拟交互控件与点击靶心反馈。
- `hotspot-calibration-studio`: 像素级热点校准工作台，支持棋盘格透明底、像素网格、拖拽与键盘微调（1px / 10px）、恢复文件默认热点及边界钳制。

### Modified Capabilities
<!-- openspec/specs/ 当前为空，无既有规格需要变更 -->

## Impact

- **受影响代码**：主要集中在 `app/Sources/` 下的视图与控制器层（`AuraCursorApp.swift`、`ContentView.swift`、`HotspotCalibrationView.swift`、`CursorController.swift`、`CursorLibrary.swift`），以及新增的 Playground AppKit 桥接视图与材质封装组件。
- **工程配置**：`app/project.yml` 保持 `MACOSX_DEPLOYMENT_TARGET: "15.0"`，使用本机 Xcode 26.3（macOS 26.2 SDK）编译以支持 `#available(macOS 26.0, *)` 条件编译。
- **非目标边界**：本提案不涉及文件夹/`Install.inf`/`.zip` 解析器、多角色 CGS 映射、菜单栏常驻 Helper 或 Web 官网开发。
