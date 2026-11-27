## Why

AuraCursor 已完成 `.cur`、`.ani` 单文件导入以及含 `Install.inf` 的文件夹指针包导入（`import-folder-inf` 已归档），但用户从网络论坛或资源站下载的 Windows 指针包绝大多数以 `.zip` 压缩包形式分发。目前用户拖入 `.zip` 会被提示暂不支持，仍需先在 Finder 中手动解压并清理零散文件。

依据 `docs/PRD.md`、`docs/mvp-prioritization.md`（切片 6）与 `docs/stories/import-windows-packs.md`（IMP-04），`.zip` 是 MVP 四种 P0 输入形态的最后一块拼图。本变更在 `AuraCursorCore` 中实现零外部依赖的安全 ZIP 解压与自动结构发现层，直接复用既有 `FolderPackImporter`、`CurParser` 与 `AniParser`，并补齐异步取消、临时目录清理与可解释结果反馈，完成 MVP 导入全闭环。

## What Changes

- **新增零外部依赖的安全 ZIP 解压器（`AuraCursorCore`）**：纯 Swift 解析 ZIP Central Directory / Local File Header，调用系统 `Compression` / `zlib` 解压 Store（0）与 Deflate（8）条目；全程在应用专用临时目录执行并在完成、失败或取消后彻底清理，绝不修改用户源 `.zip` 文件。
- **落实不可信 ZIP 安全边界与编码兼容**：
  - 严格拦截 Zip Slip（`..`）、绝对路径（`/`、`C:\`、UNC `\\`）与符号链接条目并跳过记录；自动忽略 `__MACOSX/` 与 `.DS_Store`。
  - 强制资源上限：单包解压总量 ≤ 100 MB、文件数 ≤ 200、实时流式字节计数与异常压缩比检测（防 Zip Bomb），超限立即中止并清理临时目录。
  - 明确拒绝加密 ZIP（提示“MVP 不支持加密 zip，请解压后拖入文件夹或单个文件”）；不递归解压嵌套 `.zip`（跳过并提示，仅含嵌套包时整体失败）。
  - 兼容无 UTF-8 标志的中文/GBK/CP437 文件名，无法解码时回退序号命名并保留文件，不因编码崩溃。
- **自动发现包内结构并复用 `FolderPackImporter`**：
  - 支持三种结构：① 含 `Install.inf` 的文件夹（根目录或单层包装目录/子目录，含多方案选择）；② 散落的 `.cur`/`.ani` 文件（无 INF 直接作为独立光标导入）；③ 同时存在 `Install.inf` 方案与额外散文件（优先导入方案并将未关联的额外有效光标作为独立条目导入，不静默丢弃）。
- **异步导入、可取消进度与重复保护**：
  - 将 ZIP 解压与解析放入后台任务，支持在主界面导入进度条点击“取消”，中止解压、清理临时目录且保持库不变。
  - 按内容 SHA-256 识别重复导入，保留既有条目与已校准热点，并扩展 `ImportReport` 明确标示“来自 ZIP”、方案/角色/散文件与跳过原因。

## Capabilities

### New Capabilities
- `import-zip-pack`: 安全、离线、可取消的 `.zip` 指针包解压与自动结构发现导入能力，覆盖 INF 方案、散文件、混合内容、编码兼容、防 Zip Slip / Zip Bomb / 加密 / 嵌套安全边界及临时目录清理（对应 IMP-04 与 IMP-05）。

### Modified Capabilities
- `desktop-glass-shell`: 扩展桌面工作台的拖拽、文件选择器与导入进度条——支持直接拖入或选择 `.zip` 压缩包，展示可取消的异步导入进度反馈，并在结果汇总中清晰呈现来自 ZIP 的方案角色、散文件与跳过/安全拦截原因。

## Impact

- **受影响代码**：
  - `spike/Sources/AuraCursorCore/`：新增 `ZipArchiveReader.swift`（纯 Swift ZIP 解析与安全流式解压）与 `ZipPackImporter.swift`（临时目录生命周期、结构自动发现、复用 `FolderPackImporter` / `CurParser` / `AniParser`）；`spike/Tests/AuraCursorCoreTests/` 新增 `ZipPackImporterTests.swift` 覆盖全部正/负向语料。
  - `app/project.yml`：将新增的 `AuraCursorCore` 源文件加入 `AuraCursor` 目标并重新运行 `xcodegen generate`（视实现需要链接系统 `libz` 或 `Compression.framework`）。
  - `app/Sources/CursorController.swift`：接入 `.zip` 异步导入管线、取消令牌与任务管理、多方案选择后临时目录清理及混合批次汇报。
  - `app/Sources/ContentView.swift`：更新文件选择器允许 `.zip`（`UTType.zip`）、更新拖拽引导文案，并为“正在解析…”进度条增加“取消”按钮。
- **非目标边界**：不支持 `.rar` / `.7z` / 自解压 `.exe`，不支持解密加密 ZIP、不递归解压嵌套 ZIP，不从 URL 在线下载，不在此变更中扩展除 `Normal Select` 外的系统光标角色应用。
