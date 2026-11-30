## Why

AuraCursor 已完成 CGS 生命周期闭环、四种 Windows 指针包导入形态（`.cur` / `.ani` / 文件夹+`Install.inf` / `.zip`）、十字准星热点校准以及公开 Beta 核心三角色（箭头 / 文本 / 手型）系统替换。在进入公开发布（GitHub Releases / Homebrew）与外部 Beta 测试之前，仍缺少 Slice 7 要求的三项发布前加固能力（见 `docs/PRD.md` 第 5.5 / 6.3 / 6.6 / 9.4 / 9.9 节与 `docs/mvp-prioritization.md` 切片 7）：

1. **首次启动知情说明**：首次启动时以一屏说明系统级修改范围、随时可恢复路径与崩溃最坏情况、离线与零权限承诺，降低用户对系统级工具的信任顾虑，不做恐吓营销。
2. **本地隐私脱敏 JSONL 诊断日志与导出诊断包**：记录启动、健康检查、导入结果、应用、恢复、校准与错误事件，严格不记录文件内容、完整文件路径或用户输入，并在界面提供用户主动触发的“导出诊断包”入口。
3. **语料回归与分发发布准备**：补齐 4 种输入形态 × ≥5 个有效样本（≥20 个有效包）及完整负向安全语料的自动化回归测试，配置 Release 构建的 Hardened Runtime / Developer ID 签名与公证脚本，并补充项目 `README.md` 与 `docs/release-checklist.md`。

## What Changes

- 新增纯 Swift 零依赖的本地诊断日志模块 `DiagnosticLogger.swift`（位于 `AuraCursorCore`），负责 JSONL 写入、严格路径/内容脱敏、单文件大小轮转（2MB 上限，最多保留 2 个归档）与诊断包数据生成。
- 在 `CursorController.swift` 中接入全链路诊断事件埋点（启动、健康检查、导入汇总、单角色与整包应用、恢复、校准、生命周期事件、崩溃兜底、重置与错误），并新增 `exportDiagnosticBundle(to:)` 与首次启动告知已确认状态持久化。
- 新增 `FirstLaunchDisclosureView.swift` 一屏原生毛玻璃知情说明 Sheet；在 `ContentView.swift` 中首次启动自动展示，并在工具栏“生命周期与安全”菜单及 `MenuBarView.swift` 中提供“导出诊断包…”与“使用与安全说明…”入口。
- 新增 `DiagnosticLoggerTests.swift` 与 `CorpusRegressionTests.swift` 单元测试，覆盖日志脱敏/轮转/导出校验，以及 4 种输入形态（≥20 个有效样本）+ 全套负向安全语料自动化回归。
- 更新 `app/project.yml` 增加 Release 构建的 Hardened Runtime 与可选签名参数支持，新增 `scripts/release.sh`（签名/公证/staple/打包/SHA-256）、`docs/release-checklist.md` 与 `README.md`。

## Capabilities

### New Capabilities
- `beta-hardening`: 定义首次启动知情说明、本地脱敏 JSONL 诊断日志与用户主动导出诊断包、语料自动化回归及 Release 签名公证发布准备规范。

### Modified Capabilities
- `desktop-glass-shell`: 新增主窗口首次启动知情说明 Sheet、工具栏与菜单栏的“导出诊断包…”及“使用与安全说明…”入口要求。
- `cgs-lifecycle-resilience`: 补充单角色快照 PNG 缺失走系统默认兜底恢复时同步清理 `manifest.json` 损坏条目的要求，避免阻塞后续重新应用。

## Impact

- **核心模块 (`spike/Sources/AuraCursorCore/`)**：新增 `DiagnosticLogger.swift`。
- **单元测试 (`spike/Tests/AuraCursorCoreTests/`)**：新增 `DiagnosticLoggerTests.swift`、`CorpusRegressionTests.swift`。
- **桌面应用 (`app/Sources/`)**：新增 `FirstLaunchDisclosureView.swift`；修改 `CursorSessionStore.swift`、`CursorController.swift`、`ContentView.swift`、`MenuBarView.swift`；更新 `app/project.yml`。
- **发布工程与文档**：新增 `README.md`、`scripts/release.sh`、`docs/release-checklist.md`。
- **架构边界**：保持零第三方依赖、零网络请求、零 TCC 权限、不修改用户源文件、GPL-3.0 开源协议一致。
