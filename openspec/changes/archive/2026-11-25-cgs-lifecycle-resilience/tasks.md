## 1. 工程依赖与 CGS 引擎隔离层增强

- [x] 1.1 更新 `app/project.yml`，在 `AuraCursor` 目标的 `dependencies` 中添加 `ServiceManagement.framework`，运行 `cd app && xcodegen generate` 验证工程生成无报错
- [x] 1.2 扩展 `spike/Sources/AuraSpike/CursorEngine.swift`，新增只读 `probeHealth(key:)`（返回系统版本、CGS 可读性与键探测结果）、指定目录的原始快照保存/恢复重载，以及用于唤醒/热插拔校验的 `matchesCurrentCursor(key:size:hotspot:frameCount:)` 辅助方法（27 个单元测试与 `swift build` 均已通过）

## 2. 会话持久化、登录项管理与系统事件监听

- [x] 2.1 新增 `app/Sources/CursorSessionStore.swift`，实现 `~/Library/Application Support/AuraCursor/session.json` 原子读写与持久 `snapshot/` 目录管理，支持 `lastAppliedEntryID`、`activeSessionApplied`、`cleanExit`、`lastFailureReason` 字段及异常退出检测
- [x] 2.2 新增 `app/Sources/LoginItemManager.swift`，封装 `SMAppService.mainApp` 的注册、注销、状态映射（`.enabled` / `.notRegistered` / `.requiresApproval` / `.unavailable`）、系统设置跳转与外部禁用检测逻辑
- [x] 2.3 新增 `app/Sources/SystemLifecycleObserver.swift`，监听 `NSWorkspace.didWakeNotification`（0.5s 防抖）与 `NSApplication.didChangeScreenParametersNotification`（0.4s 防抖），以及 `NSApplication.didBecomeActiveNotification` 触发登录项状态刷新

## 3. 控制器生命周期闭环整合

- [x] 3.1 升级 `app/Sources/CursorController.swift`，集成启动健康检查（区分 `ready` / `readyWithNotice` / `unavailable` 并 fail closed）、异常退出自动恢复兜底（不自动重应用并暴露恢复横幅状态）与正常重启/登录自动恢复逻辑
- [x] 3.2 改造 `CursorController.apply()` 与 `restore()`：复用首次保存的持久原始快照，引入 `applyGeneration` 守卫防止连续快速切换竞态与多余还原闪烁，实现失败回滚与 `verifyAndReapplyAfterSystemEvent()`（3 秒内完成回读/重应用或回退系统默认）
- [x] 3.3 在 `CursorController` 中实现 `resetAndRemoveAll()`（恢复默认光标 → 清理持久快照 → 注销登录项 → 清除 `session.json`，保留用户库条目与源文件）与显示器配置矩阵评估提示

## 4. 菜单栏常驻入口与桌面工作台联动

- [x] 4.1 重构 `app/Sources/AuraCursorApp.swift` 与新增 `app/Sources/MenuBarView.swift`：将 `WindowGroup` 改为单实例 `Window("AuraCursor", id: "main")`、`applicationShouldTerminateAfterLastWindowClosed` 改为 `false`，并新增 `MenuBarExtra` 菜单栏入口（展示状态、打开主窗口、一键恢复系统光标、登录自启开关、恢复并移除、退出 AuraCursor）
- [x] 4.2 更新 `app/Sources/ContentView.swift`：在工具栏状态胶囊体现引擎健康/未测试/已应用状态，新增非阻塞异常退出恢复横幅、登录项外部关闭/需审批提示横幅，以及带二次确认的“恢复并移除”与引擎受限降级 UI

## 5. 构建与生命周期实机验证

- [x] 5.1 运行 `cd app && xcodegen generate` 与 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug -derivedDataPath build build`，确认零编译错误（`BUILD SUCCEEDED`）
- [x] 5.2 实机验证核心生命周期场景并记录结果（2026-11-25 实机截图确认通过；后续可补充 Claude Code Computer Use 自动化回归）：
  - 关窗常驻与菜单栏一键恢复（CGS-02 2.2）
  - Cmd-Q / 菜单栏退出恢复与正常重开自动恢复（CGS-02 2.1）
  - `kill -9` 模拟强退后重开自动恢复并弹出异常退出横幅且不自动应用（CGS-02 2.4）
  - 1 秒内连续快速切换多个光标验证状态一致与最终恢复正常（CGS-01 1.6）
  - “恢复并移除”二次确认执行后系统光标、登录项与会话状态清理完整且源文件未删（CGS-02 2.3）
  - 休眠唤醒 / 改分辨率缩放后 3 秒内保持可见或安全回退（CGS-01 1.3 / CGS-02 2.5）
