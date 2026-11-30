## Context

`beta-hardening` 是 AuraCursor 公开 Beta 前的最后一个切片（Slice 7）。当前所有核心功能与测试均已完成并归档（48/48 单元测试通过），本设计聚焦于“可信首次体验、可排查的本地隐私日志、可重复验证的语料回归、可复用的公证分发脚手架”。

## Goals / Non-Goals

**Goals:**
- 首次启动一屏呈现真实、克制的系统级修改与恢复说明，确认后持久化状态不再重复打扰，但随时可重新查看。
- 提供零依赖、线程安全、自动轮转的本地 JSONL 事件日志（`~/Library/Application Support/AuraCursor/logs/events.jsonl`），每条事件仅包含时间戳、事件类型、来源形态/扩展名、角色、数量与脱敏消息，绝不落盘完整文件路径、光标文件内容或用户输入。
- 用户主动点击“导出诊断包…”时，通过 `NSSavePanel` 导出单个结构化 JSON 诊断文件（含环境摘要、各核心角色 CGS 探测结果、脱敏会话状态与最近日志事件），导出前再次执行路径脱敏过滤。
- 用自动化测试覆盖 PRD 附录 B.2 规定的 4 种形态 × ≥5 有效样本（共 ≥20 个）与全套负向安全语料，验证解析成功率、无崩溃、无越界写入与源文件哈希不变。
- 配置 Release 构建 Hardened Runtime 与外部环境变量驱动的签名/公证脚本（`scripts/release.sh`），不影响 Debug 本地 ad-hoc 开发体验。

**Non-Goals:**
- 不引入任何网络请求、自动上报或第三方崩溃/分析 SDK。
- 不实现自动更新（Sparkle 等），公开 Beta 采用 GitHub Releases / Homebrew 手动更新（PRD 第 8 节）。
- 不制作多步新手教程或功能引导弹窗。

## Decisions

### 1. 诊断日志放置于 `AuraCursorCore` (`DiagnosticLogger.swift`)
- **决定**：将 `DiagnosticLogger`、`DiagnosticEvent`、`DiagnosticBundle` 与路径脱敏工具放在 `spike/Sources/AuraCursorCore/DiagnosticLogger.swift`（同时加入 `app/project.yml` 源码列表）。
- **理由**：使日志格式化、路径脱敏正则/替换、文件轮转和诊断包序列化都能直接在 `swift test` 中进行高覆盖单元测试，无需依赖 AppKit UI 环境。
- **脱敏策略**：
  - 所有可选字符串字段（如 `detail`、`displayName`）写入前与导出前双阶段统一经过 `DiagnosticSanitizer.sanitize(_:)`：自动剥离 `file://[^\s]+`（含百分号编码路径如 `%E6%95%B0%E6%8D%AE`）、`/Users/[^/\s]+/...`、`/Volumes/[^/\s]+/...`、`/private/var/folders/...`、`/var/folders/...` 与 `~/...` 等绝对路径或用户目录前缀，仅保留脱敏占位符或来源形态/扩展名，绝不保留完整本机路径或用户名。
  - 日志结构本身不接收 `Data` 或文件内容字段。
- **轮转策略**：单文件达到 2MB 时将 `events.jsonl` 轮转为 `events.1.jsonl`（最多保留 1 个历史归档 + 当前文件），单次导出默认取最近 500 条事件，避免诊断包过大。

### 2. 首次启动知情说明持久化于 `CursorSessionState`
- **决定**：在 `CursorSessionState` 中增加可选字段 `hasAcknowledgedFirstLaunchDisclosure: Bool?`（默认 `nil` 视为未确认，兼容旧版 `session.json`）。
- **理由**：与现有会话持久化统一管理；执行“恢复并移除”时删除 `session.json` 视为彻底重置回初始状态（下次启动会再次展示一屏知情说明）。若以 `--open` 命令行自动化参数启动，则不阻断 CLI 流程（仅交互式正常启动时自动弹出）。

### 3. 诊断逻辑模块化拆分与损坏快照清理修复
- **决定**：
  - 将诊断埋点与诊断包构建导出拆分至独立扩展文件 `app/Sources/CursorController+Diagnostics.swift`，避免继续膨胀 `CursorController.swift`。
  - 在 `CursorEngine` 中新增 `pruneSnapshotEntry(key:from:)`，在 `CursorController.restoreSingleRoleSafely(key:)` 走 `fallbackToSystemArrow` 兜底路径时同步清理 `manifest.json` 中该键的损坏条目（若无剩余键则清理快照目录），消除单角色 PNG 缺失恢复后的重新应用死锁。

### 4. 诊断包导出形态
- **决定**：导出单个易读、易附在 GitHub Issue 中的 `AuraCursor-Diagnostic-YYYYMMDD-HHmmss.json` 文件（UTF-8 pretty-printed JSON），包含：
  - `schemaVersion`: `"1"`
  - `exportedAt`: ISO-8601 时间戳
  - `appVersion` / `buildNumber`
  - `system`: `osVersion`, `architecture` (`arm64`/`x86_64`), `displaySummary`
  - `engine`: `healthSummary`, `roleCapabilities`（每个核心角色的 CGS 键名与可读性）
  - `session`: `appliedRoles`, `wantsLaunchAtLogin`, `loginItemStatus`（不含具体文件路径）
  - `recentEvents`: 最近脱敏 JSONL 事件数组
- **理由**：单文件 JSON 无需压缩依赖、用户导出前可直接用文本编辑器审查内容确认无隐私泄露，贴进 GitHub Issue 体验最好。

### 4. Release 签名与公证配置 (`app/project.yml` + `scripts/release.sh`)
- **决定**：在 `app/project.yml` 中保持 `Debug` 配置为 `CODE_SIGN_IDENTITY: "-"`、`ENABLE_HARDENED_RUNTIME: NO`（不破坏本地开发与运行），为 `Release` 配置启用 `ENABLE_HARDENED_RUNTIME: YES` 并保留可通过 `xcodebuild` 命令行覆盖的 `CODE_SIGN_IDENTITY` 与 `DEVELOPMENT_TEAM`。
- 新增 `scripts/release.sh`，支持通过环境变量 `DEVELOPER_ID_APP`、`APPLE_TEAM_ID`、`NOTARY_PROFILE` 完成 `xcodebuild archive` → `codesign --verify` → `ditto -c -k` → `xcrun notarytool submit --wait` → `xcrun stapler staple` → 生成分发 `.zip` 与 `.sha256`；未配置证书环境变量时可显式以 `--unsigned` 模式验证 Release 构建打包流程。

## Risks / Trade-offs

- **风险**：诊断日志中若某个系统错误文案（`NSError.localizedDescription`）内嵌了本机绝对路径，可能意外泄露用户名。
  - **缓解**：所有日志字段在写入与导出双阶段均经过 `DiagnosticSanitizer.sanitize(_:)` 正则清洗（匹配 `/Users/[^/\s]+/...`、`/Volumes/...`、`~/` 等），并用单元测试专门验证含路径错误文案的脱敏结果。
- **风险**：合成测试语料虽能覆盖格式与安全边界，但不能完全替代用户手头的真实野生指针包。
  - **缓解**：在 `CorpusRegressionTests.swift` 中构造覆盖全部真实变体（多尺寸 `.cur`、PNG 帧 `.cur`、非均匀延迟/乱序 `seq`/混合尺寸 `.ani`、UTF-16LE/GB18030/多方案/大小写子目录 `Install.inf`、Deflate/Store/GBK/混合散文件 `.zip`）的 ≥20 个有效样本与完整负向安全语料，同时在 `docs/release-checklist.md` 中保留实机野生包手测清单。
