## Context

AuraCursor 已完整打通 `.cur` / `.ani` / `Install.inf` 文件夹 / `.zip` 四种导入形态与单键 `com.apple.coregraphics.Arrow` 的 CGS 生命周期闭环。当前实现中，`CursorController` 只追踪单一 `appliedItemID: UUID?` 和固定 `key = "com.apple.coregraphics.Arrow"`，`CursorRole.isApplicableInMVP` 仅对 `.arrow` 返回 `true`。

本变更按 `docs/PRD.md` Q4 决策，将系统级替换与生命周期守卫安全扩展至 **箭头（`.arrow`）/ 文本（`.ibeam`）/ 手型（`.hand`）** 三个公开 Beta 核心角色，同时保持既有单文件导入、旧版 `session.json` / `library.json` 与 `snapshot/manifest.json` 100% 向后兼容。

## Goals / Non-Goals

**Goals:**
- 在 `CursorEngine` 中建立核心三角色到 CGS 键名的隔离映射与启动只读探测，兼容 macOS 15 标准键名并为 macOS 26/27 的 `S-variant` 键名（`ArrowS` / `IBeamS`）预留探测切换。
- 实现增量多键原始快照持久化：修改任一新键前先读取并合并写入 `snapshot/manifest.json`，绝不覆盖同一键的既有原始系统快照。
- 将 `CursorController` 与 `CursorSessionStore` 升级为按角色追踪（`[CursorRole: UUID]`），支持单角色独立应用/恢复、同包核心三角色一键应用，以及退出/崩溃/唤醒/显示器变更的全角色一致恢复。
- 保持单文件导入的易用性：无角色标记的单文件（`role == nil`）默认应用为系统箭头（`.arrow`），同时允许用户从操作区将其应用到文本或手型角色（可选扩展，不增加主按钮复杂度）。

**Non-Goals:**
- 不实现其余 14 个 Windows 角色（`wait`、`cross`、`sizeNS` 等）的系统级应用（留待 v1.1）。
- 不实现按前台应用自动切换或每显示器独立光标。
- 不改变零 TCC 权限与零网络请求的架构约束。

## Decisions

### 1. 核心三角色到 CGS 键名的映射与探测策略
- **选择**：在 `CursorEngine` 中定义 `CursorTargetKeyResolver`：
  - `.arrow`：优先探测 `com.apple.coregraphics.ArrowS`（仅 macOS 26+ 且可读时），否则使用 `com.apple.coregraphics.Arrow`。
  - `.ibeam`：优先探测 `com.apple.coregraphics.IBeamS`（仅 macOS 26+ 且可读时），否则使用 `com.apple.coregraphics.IBeam`。
  - `.hand`：探测 `com.apple.cursor.13`（macOS PointingHand 系统键）。
- **逐角色健康状态**：启动时对三个核心角色分别调用只读 `copy(key:)` 探测，产出 `roleCapabilities: [CursorRole: RoleEngineCapability]`：
  - 若全部三个核心角色均不可读，整机进入既有 `unavailable` 降级模式；
  - 若 `arrow` 可读但 `hand`（例如某些系统版本下 `com.apple.cursor.13` 不可读）失败，仅禁用 `hand` 的系统应用按钮并提示原因，不影响 `arrow` 与 `ibeam` 正常使用。
- **理由**：私有 CGS 键在不同 macOS 大版本上存在差异，逐角色探测与隔离降级比全有或全无更稳健，符合 PRD 9.3 “隔离层 + fail closed”原则。

### 2. 增量多键原始快照合并（`SnapshotManifest`）
- **选择**：改造 `CursorEngine.snapshot(keys:to:)` 支持 **增量合并模式**：
  - 若 `manifest.json` 已存在，先读取现有 `SnapshotManifest`，仅对 `manifest.entries[key] == nil`（或对应 PNG 缺失）的键执行 `copy(key:)` 并追加写入；已存在的原始系统快照条目保持原样绝不覆写。
  - 当单角色恢复（例如仅恢复 `ibeam`，仍保留自定义 `arrow`）时，仅从 `manifest.entries[ibeamKey]` 恢复该键并在 `manifest` 中移除该键记录；仅当全部角色都已恢复或执行“恢复并移除”时，才删除整个 `snapshot/` 目录。
- **理由**：用户可能先应用自定义箭头，10 分钟后再应用自定义手型；如果第二次快照直接覆盖整个 `manifest.json`，就会丢失最初的原始箭头快照。增量合并彻底消除该风险。

### 3. 向后兼容的多角色会话持久化（`CursorSessionStore`）
- **选择**：在 `CursorSessionState` 中新增 `var appliedEntriesByRole: [String: UUID]?`（键为 `CursorRole.rawValue`，如 `"arrow"`、`"ibeam"`、`"hand"`），并保留既有 `lastAppliedEntryID: UUID?` 字段用于旧版本平滑读取：
  - 读取时若 `appliedEntriesByRole` 为空但 `lastAppliedEntryID != nil`，自动迁移为 `[.arrow: lastAppliedEntryID]`。
  - 写入时同步维护 `appliedEntriesByRole` 与 `lastAppliedEntryID`（指向 `.arrow` 或首个已应用条目），确保异常退出标志 `activeSessionApplied && !cleanExit` 语义完全兼容。
  - 崩溃恢复时遍历 `snapshot/manifest.json` 中的全部已快照键一次性恢复系统默认光标，并在恢复横幅中支持一键重新应用上次的整套角色配置。

### 4. 单角色应用与“同包核心角色一键应用”交互
- **选择**：
  - `CursorRole` 新增 `isApplicableInBeta: Bool`（对 `.arrow`、`.ibeam`、`.hand` 返回 `true`），保留 `isApplicableInMVP` 指向同逻辑或标记为过渡属性，确保现有库与测试无缝升级。
  - 底部检查器操作栏：
    - 选中 `.arrow` / 无角色单文件 → 主按钮“应用到系统箭头”（已应用时显示“重新应用”与“恢复此角色”）。
    - 选中 `.ibeam` → 主按钮“应用到系统文本光标”。
    - 选中 `.hand` → 主按钮“应用到系统手型光标”。
    - 若当前条目属于某个 `packID` 且该包内存在 ≥2 个可应用的核心角色条目，额外提供一个次级按钮“应用本包核心角色（N 个）”。若包内存在热点越界且未校准的核心角色条目，弹窗让用户选择 **“仅应用有效角色（跳过越界项）”** 或 **“使用中心热点一并应用”**（也可取消），避免静默跳过或误用。
    - 选中非核心角色（如 `wait`、`sizeNS`）→ 禁用应用按钮，显示“已保存，v1.1 支持应用（可试玩与校准）”。
  - 顶部状态胶囊与菜单栏：
    - 顶部状态胶囊用紧凑角色徽标展示当前已应用的角色（如 `箭头 · 文本 · 手型`），悬停可查看明细；菜单栏展开后逐行列出每个已应用角色并支持单角色恢复与“恢复全部系统光标”。

## Risks / Trade-offs

- **[`com.apple.cursor.13` 在部分应用或沙盒视图中被覆盖]** → 与 Arrow 一致，属于 macOS 应用自设 `NSCursor` 的正常平台行为；在文档与 UI 中诚实定位为系统级光标替换，不承诺强行覆盖自绘光标的应用。
- **[多角色连续注册时的 CGS 刷新开销与竞态]** → 沿用 `applyGeneration` 机制并按角色维护独立 `appliedExpectationsByRole: [CursorRole: AppliedCursorExpectation]`，整包一键应用时仅在批次末尾执行一次 `refreshCursor()`，避免屏幕多次闪烁。
- **[部分角色注册失败时的原子/隔离策略]** → 单个角色注册失败时仅回滚该角色到应用前状态，保留其他已成功应用的系统角色，并在错误横幅明确指出失败角色与原因。
