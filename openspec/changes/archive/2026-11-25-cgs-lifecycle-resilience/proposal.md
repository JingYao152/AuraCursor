## Why

AuraCursor 目前已经完成了 `.cur` / `.ani` 解析、热点校准与原生毛玻璃工作台，但系统级光标替换仍停留在“演示原型”阶段：`app/Sources/AuraCursorApp.swift` 在关闭主窗口时会直接退出应用并恢复系统光标，缺少菜单栏常驻恢复入口、`SMAppService` 登录自启、休眠/唤醒与显示器热插拔保护、崩溃/强退恢复提示以及启动引擎健康检查。

依据 `docs/PRD.md` 与 `docs/stories/cgs-cursor-loop.md`（CGS-01 / CGS-02），“系统光标永不永久丢失”和“开机/唤醒后可预期保持或安全回退”是 MVP 的最高发布红线。本变更按 OpenSpec 流程补齐完整的 CGS 生命周期闭环与防困死机制，使 AuraCursor 从“开窗演示”升级为可日常常驻使用的 macOS 系统级光标工具。

## What Changes

- **新增常驻菜单栏安全入口与窗口生命周期改造**：将主窗口改为单实例工作台并取消“关闭最后一个窗口即退出”（`applicationShouldTerminateAfterLastWindowClosed = false`）；新增常驻菜单栏入口（`MenuBarExtra`），随时展示当前系统光标状态、提供一键“恢复系统光标”、打开主窗口、切换开机自启与安全退出，确保主窗口关闭时仍可随时恢复。
- **建立会话状态持久化与崩溃/强退恢复链路**：将系统原始光标快照从临时目录迁至持久应用支持目录（`~/Library/Application Support/AuraCursor/snapshot/`），并在 `session.json` 中记录已应用条目与“干净退出”标记；若检测到上次崩溃或强制退出，启动时主动恢复系统默认光标、默认不自动重应用，并给出清晰提示与手动恢复/重应用入口；同时提供“恢复并移除”一键重置功能。
- **接入 `SMAppService` 登录自启与状态同步**：基于零 TCC 权限的原生 `SMAppService.mainApp` 实现登录项注册、注销、系统设置审批引导与外部禁用检测；正常登录或重启启动时在引擎健康的前提下自动恢复上次选择的光标。
- **新增休眠/唤醒与显示器热插拔监听**：监听 `NSWorkspace.didWakeNotification` 与 `NSApplication.didChangeScreenParametersNotification`，在 3 秒内完成防抖回读校验与按需重应用；任何异常立即 fail closed 回退系统默认光标，杜绝空白或残留光标。
- **实现启动引擎健康检查与不支持系统降级**：在 CGS 隔离层（`CursorEngine`）新增只读健康探测，区分“已验证支持”“未测试系统/显示器配置”“不支持（CGS 不可用）”；不支持时禁用系统应用并保持系统光标不变，同时保留导入、实时试玩与热点校准可用。
- **加固连续快速切换与状态一致性**：在 `CursorController` 中保证快速连点切换光标时只以最后一次选择为准，避免重复覆盖原始系统快照或造成 UI 与系统光标状态脱节。

## Capabilities

### New Capabilities
- `cgs-lifecycle-resilience`: CGS 系统光标生命周期闭环能力，涵盖常驻菜单栏恢复入口、会话与原始快照持久化、崩溃/强退检测与安全恢复、`SMAppService` 登录自启、休眠/唤醒与显示器热插拔自动校验/回退、启动引擎健康检查及“恢复并移除”重置。

### Modified Capabilities
- `desktop-glass-shell`: 扩展桌面工作台外壳以承载生命周期状态与安全控制——关闭主窗口不再退出应用、工具栏与横幅展示引擎健康状态/异常退出提示/登录项外部关闭提示，并提供“恢复并移除”与登录自启控制入口。

## Impact

- **受影响代码**：
  - `spike/Sources/AuraSpike/CursorEngine.swift`：补充只读健康探测、持久化原始快照读写与回读匹配校验接口（保持原有 CLI 子命令完全兼容）。
  - `app/Sources/AuraCursorApp.swift`：引入 `MenuBarExtra` 菜单栏入口、单实例主窗口管理及应用生命周期钩子。
  - `app/Sources/CursorController.swift`：集成会话持久化、崩溃检测、防抖/串行重应用、登录项与系统事件协调。
  - `app/Sources/ContentView.swift`：新增引擎健康状态提示、异常退出恢复横幅、登录自启与“恢复并移除”操作入口。
  - `app/Sources/` 新增模块：`CursorSessionStore.swift`、`LoginItemManager.swift`、`SystemLifecycleObserver.swift`、`MenuBarView.swift`（或按实现合并精简）。
- **工程配置**：`app/project.yml` 新增 `ServiceManagement.framework` 依赖，保持 `MACOSX_DEPLOYMENT_TARGET: "15.0"` 与零 TCC 权限要求。
- **非目标边界**：本变更仍仅应用 Normal Select（系统 Arrow），不涉及多角色映射（Text/Hand 等）、文件夹/`Install.inf`/`.zip` 导入、无缝跨屏热插拔重渲染或自动更新机制。
