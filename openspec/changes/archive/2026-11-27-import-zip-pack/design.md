## Context

AuraCursor 已完成单文件（`.cur`/`.ani`）与文件夹（`Install.inf`）导入，`AuraCursorCore` 中已沉淀 `CurParser`、`AniParser`、`InfParser` 与 `FolderPackImporter`，并保持零第三方依赖（遵循 GPL-3.0 与精简构建策略）。当前 `CursorController` 遇到 `.zip` 文件时会直接作为不支持项跳过。

本变更落地 MVP 切片 6（IMP-04：`.zip` 指针包导入）。核心思路是把 `.zip` 严格定位为“不可信容器层”：在 `AuraCursorCore` 内实现受控、可取消、零外部依赖的安全解包器，将有效内容解压到应用专用临时目录后，自动识别其中的 `Install.inf` 目录与散落 `.cur`/`.ani` 文件，分别复用 `FolderPackImporter` 与单文件解析器完成原子入库，并在任何退出路径（成功、取消、错误、多方案选择结束）下确保临时目录被彻底清除。

## Goals / Non-Goals

**Goals:**
- 在 `AuraCursorCore` 中实现零外部依赖的纯 Swift ZIP 读取与安全流式解压（`ZipArchiveReader`），支持 Store（0）与 Deflate（8），复用 macOS 系统 `Compression` 框架（或 `libz`）解压，不引入外部 SPM 包。
- 严格执行 PRD 与 IMP-04 的全部安全边界：单包解压总量 ≤ 100 MB、文件数 ≤ 200、异常压缩比 / 流式实际解压字节监控（防 Zip Bomb）、拦截 Zip Slip / 绝对路径 / 符号链接、忽略 `__MACOSX` / `.DS_Store`、拒绝加密 ZIP、跳过嵌套 `.zip`（0 层递归）。
- 支持 UTF-8、GB18030（常见中文 Windows ZIP）与 CP437 文件名解码，不可解码时回退序号文件名并保留内容。
- 自动发现 ZIP 内三种有效结构（仅 INF 文件夹、仅散落 `.cur`/`.ani`、INF 文件夹 + 额外散文件），支持多方案显式选择且不静默丢弃额外有效文件。
- 支持异步导入与用户随时取消（释放临时目录、保持库不变），并与现有 `ImportReport` 和重复校准保护无缝整合。

**Non-Goals:**
- 不支持 `.rar`、`.7z` 或自解压 `.exe` 容器。
- 不支持密码输入或加密 ZIP 解密（MVP 明确拒绝并给出清晰指引）。
- 不支持嵌套 ZIP 递归解压（仅跳过并提示）。
- 不修改用户源 `.zip` 文件，不访问网络，不在本变更中扩大系统级光标应用角色范围（仍以 `Normal Select` 为 MVP 基线）。

## Decisions

### 1. 纯 Swift Central Directory 解析 + 系统 `Compression` / `zlib` 流式解压
- **选择**：在 `spike/Sources/AuraCursorCore/ZipArchiveReader.swift` 中手动解析 ZIP End of Central Directory（EOCD，含 ZIP64 检测保护）、Central Directory File Headers 与 Local File Headers，对 Deflate（method 8）调用 macOS 内置 `Compression`（`COMPRESSION_ZLIB` / `compression_stream_process`）进行分块流式解压。
- **理由**：
  - 保持 `spike/Package.swift` 与 `app/project.yml` 零第三方依赖，避免 GPL-3.0 许可证兼容风险与额外依赖维护成本。
  - 手动解析 Central Directory 可直接读取 General Purpose Bit Flag（bit 0 加密标志、bit 11 UTF-8 标志）、Unix external file attributes（精确识别 `S_IFLNK` 符号链接条目）、原始文件名字节（便于自定义 UTF-8 → GB18030 → CP437 解码链）以及压缩/未压缩大小。
  - 分块流式解压在写入磁盘的同时累加实际已解压字节数，彻底防止恶意伪造 Header `uncompressedSize` 绕过 100 MB 上限的 Zip Bomb 攻击。
- **备选方案**：调用 `/usr/bin/unzip` 或 `ditto` 子进程。子进程难以细粒度拦截符号链接、自定义 GBK 编码回退、精确识别加密/嵌套条目与实时监控压缩比，且有参数注入与进程管理风险，故不采用。

### 2. 安全防护阈值与流式校验规则
- **选择**：在 `ZipSecurityLimits` 中集中定义可配置上限（测试可覆写以便快速构造边界单测）：
  - `maxEntryCount = 200`（不含纯目录条目与已忽略的 `__MACOSX`/`.DS_Store`）；
  - `maxTotalUncompressedBytes = 100 * 1024 * 1024`（100 MB）；
  - `maxSingleFileBytes = 10 * 1024 * 1024`（10 MB，与 `.cur`/`.ani` 上限一致；对 `Install.inf` 沿用 1 MB 上限）；
  - `maxCompressionRatio = 100.0`（对实际解压超过 1 MB 且压缩后大小 > 0 的条目触发异常压缩比拦截，防止高倍全零 Zip Bomb）。
  - 加密检测：一旦任意条目设置 General Purpose Bit Flag bit 0（`0x0001`）或压缩方式为 99（WinZip AES），立即判定为加密 ZIP，终止解压并抛出 `.encryptedArchive`，提示“MVP 不支持加密 zip，请解压后拖入文件夹或单个文件”。
  - 路径安全：将 `\` 规范化为 `/`，拒绝空路径、以 `/`、盘符（`C:`）、UNC（`\\`）开头的绝对路径，拒绝包含 `..` 路径段，拒绝 Unix 符号链接属性（`(externalAttr >> 16) & 0o170000 == 0o120000`）；越界或符号链接条目单条跳过并记录“路径越界/符号链接，已跳过”，不直接中止包内其他有效文件（若最终无任何有效文件则整体失败）。
  - 嵌套 ZIP：扩展名为 `.zip` 的内部条目直接跳过并记录提示“不支持嵌套 zip，已跳过”；若包内仅含嵌套 zip 而无其他有效光标，则整体失败并给出明确提示。

### 3. 文件名编码兼容策略
- **选择**：
  - 若条目设置了 UTF-8 标志（bit 11 = `0x0800`），严格按 UTF-8 解码。
  - 未设置 UTF-8 标志时，按顺序尝试：① UTF-8 → ② GB18030（`CFStringEncodings.GB_18030_2000`，覆盖简体中文 Windows 压缩包）→ ③ CP437（`CFStringEncodings.dosLatinUS`，ZIP 传统默认编码）。
  - 若所有编码均无法得到合法路径，保留原始扩展名并按 `entry_001.cur` 形式生成序号安全文件名，在导入警告中注明文件名编码已回退，绝不崩溃。

### 4. 自动结构发现与混合内容处理（`ZipPackImporter`）
- **选择**：解压完成后，在本次导入专属临时目录 `tmpDir` 内按以下规则发现结构：
  1. 扫描 `tmpDir` 下不区分大小写的 `Install.inf` 所在目录（优先顶层根目录；若根目录仅有一个非隐藏子目录，则检查该单层包装目录；也支持收集位于二级子目录的 `Install.inf`）。
  2. 若存在 `Install.inf` 目录：对每个 INF 目录调用 `FolderPackImporter.inspect(folderURL:)`。
     - 若检测到多方案，将 `tmpDir` 的所有权暂挂到 `PendingSchemeSelection`（关联 `cleanupURL`），待用户选定方案或取消后再执行 `FolderPackImporter.importScheme(...)` 并清理 `tmpDir`。
     - 记录 INF 方案实际引用的所有已规范化文件路径集合 `consumedPaths`。
  3. 扫描 `tmpDir` 中所有未被 `consumedPaths` 消费的 `.cur` / `.ani` 文件（忽略 `__MACOSX`、`.DS_Store`）：
     - 若无 INF 目录（场景 4.2）：将全部散落 `.cur`/`.ani` 逐个通过 `CurParser`/`AniParser` 解析，作为“来自 ZIP”的独立条目（`packName = zipName`，`role = nil` 使其保留可应用性或按文件名展示）入库。
     - 若同时存在 INF 目录与额外散文件（场景 4.3）：优先导入 INF 方案，再将未被 INF 引用的散落 `.cur`/`.ani` 作为“未关联角色”的独立条目一并导入，并在结果页分别列出，绝不静默丢弃。

### 5. 异步执行、协作式取消与临时目录生命周期
- **选择**：
  - 在 `CursorController` 中将导入队列改为由 `Task` 驱动的异步流程（`@Published private(set) var canCancelImport = false`），解压与解析耗时步骤在后台执行，周期性检查 `Task.isCancelled` / `shouldCancel` 回调。
  - 用户点击“取消”时立即取消当前 `Task`，`ZipArchiveReader` 在下一个分块边界中断解压并抛出 `CancellationError`，`defer` 块确保立即删除 `tmpDir`，本地库与当前预览/已应用状态完全不变。
  - 应用正常退出或新导入开始前，同样清理任何尚未释放的暂挂临时目录（例如用户关闭多方案弹窗时）。

### 6. 重复导入体验（场景 4.10）
- **选择**：
  - 沿用 `CursorLibrary.addPackEntries(...)` 与单文件 SHA-256 去重机制：重复内容默认保留既有条目及其已保存的热点校准，不覆盖、不降级可应用性，并在结果报告中明确说明“已保留现有条目与校准”。
  - 当整个 ZIP 导入的所有有效条目均已存在于库中时，在 `ImportReport` 中清晰提示“已导入过相同内容（已保留现有条目与校准）”，并提供显式的“仍要导入副本”快捷操作以满足用户主动保留副本的需求。

## Risks / Trade-offs

- **[ZIP64 或非标准压缩方法（如 Deflate64 / LZMA / BZip2）]** → MVP 明确支持标准 ZIP（Store 0 / Deflate 8）；遇到未知压缩方法时跳过该条目并提示“不支持的压缩算法（方法 N），已跳过”，不崩溃；若遇到损坏的 EOCD 或截断流，清晰报错并清理临时目录。
- **[多方案 ZIP 弹窗打开期间临时目录驻留]** → 通过 `PendingSchemeSelection` 持有 `temporaryDirectoryURL`，无论用户点击“确认”、“取消”、关闭窗口还是退出应用，均由统一清理方法移除该目录；启动时亦可顺带清理上次异常崩溃遗留的 `AuraCursor-zip-*` 临时目录。
- **[散文件与 INF 共存时的重复引用]** → 通过对比解析后的规范路径（大小写不敏感）准确排除 INF 已引用的文件，避免同一光标既按角色导入又被当作散文件重复汇报。
- **[后台线程与 `@MainActor` 状态同步]** → `ZipArchiveReader` 与 `ZipPackImporter` 全部设计为纯 `Sendable` 无状态值类型/结构体，在后台 `Task.detached` 执行 I/O 与解压，仅将最终结构化结果或取消状态切回 `@MainActor` 更新 `CursorLibrary` 与 SwiftUI 状态。
