## Why

设计师（Figma / Blender）与跨平台远程办公者（Windows App / Parallels / VMware）在特定前台应用中需要自动回退为 macOS 原生系统光标或切换为指定光标方案，避免远程桌面内光标残留或高精度设计场景中的视觉干扰。按前台应用自动回退/切换是 `docs/mvp-prioritization.md` 中 v1.1 的核心 P1 能力。

## What Changes

- 新增纯 Swift、零依赖的前台应用规则模型、匹配引擎与本地 JSON 持久化存储（`AppCursorRule`、`AppCursorRuleEngine`、`AppCursorRuleStore`），内置远程桌面、虚拟机与设计软件的一键推荐预设。
- 扩展 `SystemLifecycleObserver`，通过公开的 `NSWorkspace.didActivateApplicationNotification` 实现**零 TCC 权限**（无需辅助功能或输入监控）的前台应用切换防抖监听，并自动忽略 AuraCursor 自身窗口激活。
- 在 `CursorController` 中实现“用户基准光标状态”与“前台应用规则临时覆盖态”的严格隔离：切入命中规则的应用时临时回退系统默认或切换指定光标/指针包，离开时自动恢复用户的基准自定义光标；用户手动恢复、退出应用或重置时彻底清理基准与临时状态。
- 新增桌面端“按应用规则”管理面板（`AppRulesSheet`）与菜单栏/工具栏快捷入口，支持从运行中应用、`.app` 选择器或推荐预设添加规则，并实时展示当前生效的按应用覆盖状态。

## Capabilities

### New Capabilities
- `per-app-cursor-rules`: 基于零 TCC 前台应用监听的按应用自动回退系统光标与自动切换光标方案能力，含规则管理界面、推荐预设与基准状态隔离恢复。

### Modified Capabilities
- 无（保持既有全局应用、快照保护与崩溃恢复逻辑完全向后兼容）。

## Impact

- `spike/Sources/AuraCursorCore/AppCursorRule.swift`: 新增规则模型、匹配引擎、预设模板与本地存储。
- `app/project.yml`: 将 `AppCursorRule.swift` 纳入 macOS 应用构建目标。
- `app/Sources/SystemLifecycleObserver.swift`: 增加零 TCC 前台应用激活防抖回调。
- `app/Sources/CursorController.swift`: 引入基准光标与临时覆盖状态隔离、按应用自动回退/切换、离开自动恢复及全局开关。
- `app/Sources/AppRulesSheet.swift`、`ContentView.swift`、`MenuBarView.swift`: 新增规则管理弹窗、工具栏与菜单栏入口及实时状态显示。
- `spike/Tests/AuraCursorCoreTests/AppCursorRuleTests.swift`: 新增规则匹配、大小写归一化、自身忽略、开关禁用与持久化单元测试。
