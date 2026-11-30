## 0. 复审遗留 P1 快照清理修复

- [x] 0.1 在 `spike/Sources/AuraSpike/CursorEngine.swift` 新增 `pruneSnapshotEntry(key:from:)`，并在 `app/Sources/CursorController.swift` 的 `restoreSingleRoleSafely(key:)` 兜底分支中同步清理损坏快照条目，验证单角色 PNG 缺失恢复后可重新应用

## 1. 本地脱敏诊断日志核心模块

- [x] 1.1 新增 `spike/Sources/AuraCursorCore/DiagnosticLogger.swift`（`DiagnosticSanitizer` 覆盖普通路径与 `file://` 编码路径、`DiagnosticEvent`、`DiagnosticBundle`、`DiagnosticLogger` JSONL 追加写入与 2MB 轮转）
- [x] 1.2 在 `app/project.yml` 中引入 `DiagnosticLogger.swift`，并为 Release 配置启用 `ENABLE_HARDENED_RUNTIME: YES`

## 2. 会话与控制器集成

- [x] 2.1 在 `app/Sources/CursorSessionStore.swift` 中新增向后兼容的 `hasAcknowledgedFirstLaunchDisclosure: Bool?` 字段
- [x] 2.2 新增 `app/Sources/CursorController+Diagnostics.swift` 并在 `CursorController.swift` 中集成全链路脱敏埋点（启动、健康检查、导入、应用、恢复、校准、生命周期、崩溃兜底、重置与错误）
- [x] 2.3 实现 `shouldShowFirstLaunchDisclosure`、`acknowledgeFirstLaunchDisclosure()` 与 `exportDiagnosticBundle(to:)`

## 3. 首次启动知情说明与诊断导出 UI

- [x] 3.1 新增 `app/Sources/FirstLaunchDisclosureView.swift` 一屏原生毛玻璃知情说明 Sheet
- [x] 3.2 更新 `app/Sources/ContentView.swift` 与 `app/Sources/MenuBarView.swift`，接入首次启动自动弹出、工具栏“使用与安全说明…”与“导出诊断包…”（`NSSavePanel`）

## 4. 语料回归测试与发布准备

- [x] 4.1 新增 `spike/Tests/AuraCursorCoreTests/DiagnosticLoggerTests.swift`，验证路径脱敏、JSONL 格式、轮转与诊断包序列化
- [x] 4.2 新增 `spike/Tests/AuraCursorCoreTests/CorpusRegressionTests.swift`，覆盖 4 种形态 × ≥5 有效样本（≥20 个）与完整负向安全语料回归（验证解析成功率、无崩溃、无越界、源文件哈希不变）
- [x] 4.3 新增 `README.md`、`scripts/release.sh`（支持 `--unsigned` 与 Developer ID 签名/公证/staple/SHA-256）与 `docs/release-checklist.md`

## 5. 端到端构建与验收验证

- [x] 5.1 运行 `swift test --disable-sandbox` 确认全部单元测试与语料回归通过
- [x] 5.2 运行 `xcodegen generate` 与 `xcodebuild`（Debug + Release 无签名验证构建）确认应用编译通过，并验证 `openspec validate beta-hardening`
