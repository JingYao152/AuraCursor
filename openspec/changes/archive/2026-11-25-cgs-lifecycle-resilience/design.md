## Context

AuraCursor 当前（`app/` + `spike/Sources/AuraSpike/CursorEngine.swift`）已能在 macOS 15.8.1 上完成单次系统箭头替换与退出恢复，但存在以下结构性短板：
1. `AuraCursorApp.swift` 的 `applicationShouldTerminateAfterLastWindowClosed` 返回 `true`，用户一关闭主窗口就退出应用并还原光标，无法常驻使用。
2. `CursorEngine.apply` 每次都把系统原始快照写入 `/var/folders/...` 临时目录，重启或崩溃后快照可能丢失，且连续切换光标时容易重复快照或误把自定义光标当作“原始快照”。
3. 缺少 `SMAppService` 登录自启、休眠唤醒与显示器热插拔事件监听，也缺少崩溃/强退判定与启动健康检查。

动机与范围见 `proposal.md`，完整行为契约见 `specs/cgs-lifecycle-resilience/spec.md` 与 `specs/desktop-glass-shell/spec.md`。

## Goals / Non-Goals

**Goals:**
- 达成 `docs/stories/cgs-cursor-loop.md`（CGS-01 / CGS-02）的全部核心生命周期验收门槛，实现“系统光标永不永久丢失”的 fail closed 安全基线。
- 提供无需打开主窗口即可随时操作的常驻菜单栏入口（状态展示、一键恢复、打开主窗口、登录自启、安全退出）。
- 基于原生 `SMAppService.mainApp` 在零 TCC 权限前提下支持开机自启与登录后恢复，妥善处理系统设置审批与外部禁用状态。
- 在睡眠唤醒与显示器拔插/分辨率变更后 3 秒内自动确认或重应用，失败立即回退系统默认光标。
- 在 CGS 隔离层内置启动健康检查与支持矩阵分级，不支持系统时安全降级为“导入/试玩/校准”只读检查器。

**Non-Goals:**
- 不申请辅助功能（Accessibility）或输入监控（Input Monitoring）等任何 TCC 权限，不要求关闭 SIP 或修改系统文件。
- 不在本变更中扩展多角色（IBeam / PointingHand 等）CGS 注册，仍只管理 Normal Select（`com.apple.coregraphics.Arrow`，并预留版本键解析入口）。
- 不实现每显示器独立光标切片或无闪烁热插拔重渲染（v1.1 范围）。
- 不实现崩溃后由独立守护进程在毫秒级自动拉起或后台强杀即时恢复（遵循 PRD 承诺：最迟下次登录恢复默认，下次启动提示且不自动应用）。

## Decisions

### 1. 常驻形态：SwiftUI `MenuBarExtra` + 单实例主窗口（`Window`）
- **选择**：在 `AuraCursorApp.swift` 中将 `WindowGroup` 替换为单实例 `Window("AuraCursor", id: "main")`，新增 `MenuBarExtra`（使用 `.menu` 样式保持原生轻量与低内存占用），并将 `AppDelegate.applicationShouldTerminateAfterLastWindowClosed` 改为 `false`。
- **理由**：`MenuBarExtra` 为 macOS 13+ 原生 API，天然支持 SwiftUI `@ObservedObject` 状态同步，主窗口关闭后用户仍可在菜单栏一键点击“恢复系统光标”或“打开 AuraCursor”；单实例 `Window` 避免从菜单栏重复打开多个主窗口造成状态混淆。
- **备选方案**：独立 LaunchAgent / Helper 进程常驻。单进程菜单栏应用已足够满足 MVP 驻留与恢复需求，引入独立 Helper 会显著增加签名、IPC 与卸载复杂度，暂不采用。

### 2. 原始系统快照持久化与会话状态机（`CursorSessionStore`）
- **选择**：在 `~/Library/Application Support/AuraCursor/` 下新增：
  - `snapshot/`：仅在“当前未应用自定义光标且不存在有效系统原始快照”时，由 `CursorEngine.snapshot(keys:to:)` 写入一份系统原始 Arrow 快照。后续连续切换 A → B → C 时复用该原始快照，直到执行恢复并清理，避免把前一个自定义光标误存为“系统原始快照”。
  - `session.json`：原子写入会话状态结构 `CursorSessionState`：
    - `lastAppliedEntryID: UUID?`（上次用户主动应用的库条目 ID，供正常重启/登录自启恢复）
    - `activeSessionApplied: Bool`（当前进程是否处于已应用自定义光标状态）
    - `cleanExit: Bool`（进程上次是否通过正常退出或显式恢复结束）
    - `lastFailureReason: String?`（用于记录登录后重应用或唤醒恢复失败原因并在打开界面时提示）
    - `updatedAt: Date`
- **崩溃/强退判定逻辑**：
  - 应用启动时读取 `session.json`：若 `activeSessionApplied == true && cleanExit == false`，判定为上次异常退出（崩溃/强退）。
  - 启动恢复动作：优先尝试用持久 `snapshot/` 恢复系统默认 Arrow（若快照缺失则调用 `engine.remove(key:)` 回退系统箭头），将 `activeSessionApplied = false`、`cleanExit = true` 写回磁盘，在内存中设置 `didRecoverFromCrash = true` 并在 UI 展示明确横幅提示，**绝不自动重应用**。
  - 若上次为正常退出（`cleanExit == true`）且 `lastAppliedEntryID != nil`（且不是 `--open` CLI 调试覆盖）：当健康检查通过且目标条目仍存在、热点有效时，自动重应用该条目；若失败则回退系统默认并记录 `lastFailureReason`。
- **理由**：仅依赖内存 `snapshotDirectory` 与 `/tmp` 无法跨重启/崩溃存活；通过 `cleanExit` 标志与持久快照目录，能在零额外守护进程的前提下可靠识别异常退出并履行“默认不自动应用 + 提示用户”的安全契约。

### 3. 启动健康检查与支持矩阵分级（`EngineHealthStatus`）
- **选择**：在 `CursorEngine` 中新增只读 `probeHealth(key:)` 方法，返回结构化健康状态：
  - `.ready(osVersion: String, displaySummary: String)`：macOS 15.x 且 CGS 只读 `copy(key:)` 成功且显示器配置在常见 1x/2x 矩阵内。
  - `.readyWithNotice(osVersion: String, notice: String)`：CGS 探测成功，但当前处于未验证的 macOS 主版本（如 macOS 26+）或非常见显示器/镜像组合，允许用户操作但显式提示“当前配置未测试”，不伪装成已支持。
  - `.unavailable(reason: String)`：CGS 连接或只读回读失败（或系统版本低于 macOS 15），fail closed 禁用所有“应用到系统箭头”入口，系统光标保持原样，导入/试玩/校准继续可用。
- **理由**：私有 API 存在随系统升级失效的风险，在入口层做只读探测并区分“已支持 / 未测试 / 不可用”可直接满足 PRD 9.3 与 CGS-01 场景 1.4 / CGS-02 场景 2.7 的要求。

### 4. `SMAppService` 登录自启封装（`LoginItemManager`）
- **选择**：新增 `LoginItemManager` 封装 `ServiceManagement.SMAppService.mainApp`，对外暴露枚举状态：`.enabled`、`.notRegistered`、`.requiresApproval`、`.unavailable(String)`，并提供 `setEnabled(_:)`, `refreshStatus()`, `openSystemSettings()`。
- **外部禁用检测**：监听 `NSApplication.didBecomeActiveNotification` 与菜单栏打开时机刷新 `SMAppService.mainApp.status`。若本地偏好记录用户曾启用登录自启，但系统当前返回 `.notRegistered` 或 `.requiresApproval`，界面温和展示“登录自启已关闭 / 需在系统设置允许”状态与一键启用/跳转入口，不弹阻断式警告框。
- **理由**：`SMAppService` 是 macOS 13+ 官方登录项方案，无需 TCC 权限，也符合 Apple 签名与公证规范；在本地 ad-hoc 签名调试时可能返回 `.requiresApproval` 或注册错误，封装层需优雅转为可读中文提示。

### 5. 休眠/唤醒与显示器热插拔保护（`SystemLifecycleObserver`）
- **选择**：在 `SystemLifecycleObserver` 中注册两个系统通知：
  - `NSWorkspace.shared.notificationCenter` → `NSWorkspace.didWakeNotification`（延迟 0.5 秒防抖，确保 WindowServer 与显示管线恢复完成）。
  - `NotificationCenter.default` → `NSApplication.didChangeScreenParametersNotification`（延迟 0.4 秒防抖，合并多屏同时变化引发的连续通知）。
- **校验与恢复策略**：
  - 仅在 `appliedItemID != nil` 时触发校验：先通过 `engine.copy(key:)` 回读当前系统光标的尺寸、热点与帧数；若与已应用条目一致则仅刷新状态，若不一致（被系统重置）则自动重应用当前条目。
  - 整个流程严格控制在 3 秒超时预算内；若重应用失败，立即调用 `restoreIfNeeded()`（必要时回退 `engine.remove(key:)`）并写入错误提示，确保绝不出现空白光标。
  - 每次显示器参数变化后同步刷新显示器配置健康摘要，若命中未测试组合则更新 UI 提示。

### 6. 快速连续切换防竞态保护
- **选择**：在 `CursorController` 中维护递增的 `applyGeneration: UInt64`（并确保所有应用/恢复动作均在 `@MainActor` 上按序完成），每次 `apply()` 仅使用首次保存的持久原始快照，不中途执行多余的 `restore → snapshot → apply` 闪烁循环，而是直接覆盖注册新光标并在失败时回滚到上一次稳定状态或系统原始快照。
- **理由**：现有 `apply()` 每次切换都先 `restoreIfNeeded()` 再重新拍快照，既增加私有 API 调用次数又容易在快速连点时引发画面闪烁和状态错乱。复用原始快照并加世代号守卫可彻底消除竞态。

### 7. “恢复并移除”一键重置流程
- **选择**：在菜单栏与主窗口设置/操作区提供明确带二次确认的“恢复并移除”动作，按顺序执行：
  1. 恢复系统默认光标并删除持久 `snapshot/`；
  2. 若登录项已注册，调用 `SMAppService.mainApp.unregister()`；
  3. 清除 `session.json` 中的应用状态与自启偏好；
  4. 保留用户本地光标库条目与所有用户原始指针文件（弹窗文案明确告知不会删除用户源文件）。

## Risks / Trade-offs

- **[ad-hoc 签名下 `SMAppService.mainApp.register()` 行为差异]** → 在未配置 Developer ID 的本地 Debug 构建中，macOS 可能返回 `.requiresApproval` 或 `SMError`。`LoginItemManager` 必须捕获错误并给出明确中文指引（如打开“系统设置 → 通用 → 登录项与扩展”），不能导致应用崩溃或阻断正常应用光标。
- **[睡眠唤醒后 WindowServer 就绪时机因外设/扩展坞而异]** → 0.5 秒防抖后首次回读/重应用若遇到短暂 CGS 忙碌错误，允许在 3 秒总预算内做 1 次短间隔重试（例如 0.8 秒后）；仍失败则果断 fail closed 回退系统默认并记录原因。
- **[菜单栏常驻改变现有 `--apply` CLI 调试退出习惯]** → 保留 Cmd-Q / 菜单栏“退出 AuraCursor”触发 `applicationWillTerminate` 自动恢复系统光标；同时在 `AppDelegate` 识别 `--quit-on-close` 或现有自动化测试语义，确保开发验证脚本可控。
- **[强制退出（`kill -9`）后系统光标可能短暂残留自定义图像]** → macOS 进程被 `SIGKILL` 时无法执行用户态析构代码，属于平台物理限制。通过 `session.json` 的 `cleanExit = false` 机制，确保用户重新登录（若系统本身重置）或重新打开 AuraCursor 时立即恢复系统默认并明确告知原因，与 `docs/stories/cgs-cursor-loop.md` 场景 2.4 保持一致。
