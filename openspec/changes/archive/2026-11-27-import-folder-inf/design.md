## Context

AuraCursor 当前（`spike/Sources/AuraCursorCore/` + `app/Sources/`）已支持单文件 `.cur` / `.ani` 解析、SHA-256 去重入库、实时试玩、热点校准与 CGS 生命周期闭环。现有 `CursorLibrary` 将单文件以平坦 `[LibraryEntry]` 数组存储在 `~/Library/Application Support/AuraCursor/library/library.json` 中，`CursorController.importOne` 目前遇到目录会直接抛出错误。

本变更落地 MVP 阶段 5（文件夹 + `Install.inf` 导入），并将核心解析与安全路径逻辑沉淀到 `AuraCursorCore`，供后续阶段 6（`.zip` 指针包导入）直接复用。

## Goals / Non-Goals

**Goals:**
- 在 `AuraCursorCore` 中实现纯 Swift、零外部依赖的只读 `Install.inf` 文本解析器，覆盖单/多方案、UTF-8 / UTF-16LE（带/无 BOM）/ ANSI 编码与 Windows 标准指针角色槽位映射。
- 建立严格的安全路径边界，100% 拦截 `..` 路径穿越、绝对路径、UNC 路径、外部环境变量与目录外符号链接，同时支持文件夹内大小写不敏感匹配与子目录引用。
- 以向后兼容方式扩展 `CursorLibrary`，支持将包内所有有效角色原子入库、保留已有单文件条目与校准偏移，并在 MVP 内仅允许应用 `Normal Select`（箭头），其余角色可试玩与校准。
- 实现可解释的导入结果汇总（成功 / 部分成功 / 失败）、多方案选择弹窗及基础键盘/VoiceOver 可访问性。

**Non-Goals:**
- 不在本变更中处理 `.zip` 压缩包（下一步 `import-zip-pack` 负责安全解压并复用本变更的文件夹解析器）。
- 不对不含 `Install.inf` 的文件夹进行全目录递归扫描或文件名猜测（按 IMP-03 场景 3.6 给出明确提示）。
- 不执行 `Install.inf` 中的任何安装指令、注册表写入或 shell 片段。
- 不在本变更中将文本（IBeam）/ 手型（Hand）等其余角色注册到 CGS（留待公开 Beta 前的 `beta-roles-and-hardening` 变更）。

## Decisions

### 1. 纯 Swift `InfParser` 沉淀在 `AuraCursorCore`
- **选择**：在 `spike/Sources/AuraCursorCore/` 新增 `CursorRole.swift`、`InfParser.swift` 与 `FolderPackImporter.swift`，并编写对应的 `XCTest` 单元测试套件。
- **理由**：将格式解析、编码探测、角色映射与路径安全校验与 SwiftUI/AppKit 解耦，一方面可直接在 `swift test` 中构建丰富正/负向语料回归（UTF-16LE、GBK/ANSI、`..\..\`、符号链接、缺文件、多方案），另一方面能让后续 `import-zip-pack` 解包后零改造成本直接复用。
- **备选方案**：把 INF 解析写在 `app/Sources/` 内。会导致无法通过 `spike` 的 SwiftPM 测试套件做纯逻辑快速回归，不利于安全边界验证，故不采用。

### 2. `Install.inf` 编码探测与安全文本解析策略
- **选择**：
  - **编码解码顺序**：优先识别 BOM（UTF-8 `EF BB BF`、UTF-16LE `FF FE`、UTF-16BE `FE FF`）；无 BOM 时检查前 512 字节中偶数/奇数位 `0x00` 比例以识别无 BOM 的 UTF-16LE；再尝试 UTF-8；最后依次回退 GB18030（覆盖常见中文 Windows ANSI 包）与 Windows-1252（Latin-1）；仍含不可解码字段时生成可读回退名（如 `未命名方案`）并在结果中提示。
  - **INI 段解析**：仅按行解析 `[Section]` 与 `Key = Value`（忽略 `;` 注释与空行），提取 `[Strings]` 字符串表与含 `Control Panel\Cursors\Schemes` 的注册表段（`[Scheme.Reg]` 或 `[DefaultInstall]` 中 `AddReg` 指向的段）。绝不解析或执行 `RunOnce`、`DelFiles`、shell 命令或系统注册表副作用，遇到无法安全映射的段直接忽略并记录提示。
  - **方案与角色映射**：对每条 `Control Panel\Cursors\Schemes` 记录，先仅用 `[Strings]` 表展开 `%Var%` 占位符，再按逗号拆分至多 17 个 Windows 标准指针槽位（依次对应 `arrow` / `help` / `appStarting` / `wait` / `cross` / `ibeam` / `handwriting` / `no` / `sizeNS` / `sizeWE` / `sizeNWSE` / `sizeNESW` / `sizeAll` / `upArrow` / `hand` / `pin` / `person`）。每个角色引用剥离 Windows 虚拟安装目录前缀（如 `%10%\%CUR_DIR%\`、`%24%\%CUR_DIR%\`）后转为包内相对路径。
  - **多方案处理**：若解析出 `> 1` 个方案，返回 `InfParseResult.multipleSchemes([InfScheme])`，由上层弹出方案选择器让用户显式单选，不静默合并。

### 3. 安全路径边界与大小写不敏感查找（`FolderPackImporter`）
- **选择**：
  - 根目录只查找顶层不区分大小写的 `install.inf`；若不存在，直接抛出明确错误 `missingInstallInf` 并提示“文件夹导入需要 Install.inf；可拖入单个文件，或把文件夹压缩为 zip（zip 内散文件可直接导入）”。
  - 对定位到的 `Install.inf` 文件本身先校验其为常规文件（拒绝符号链接）且大小 `<= 1 MB`，否则立即拒绝读取并报错。
  - 对每个相对路径做四重安全校验：
    1. 将 `\` 统一转为 `/` 后，拒绝以 `/`、盘符（`C:`）、UNC（`\\`）开头的绝对路径；
    2. 拒绝任何包含 `..` 路径段或未展开的未知环境变量（如 `%TEMP%`、`%WINDIR%`）的引用；
    3. 在根目录内逐级不区分大小写匹配子目录与文件名，确保兼容 Windows 包常见的大小写不一致；
    4. 对解析出的每个路径分量与目标文件检查 `isSymbolicLinkKey`，且最终 `resolvingSymlinksInPath().standardizedFileURL.path` 必须严格以根目录规范路径加 `/` 为前缀；任一越界或符号链接直接跳过并记录“路径越界，已跳过”警告，绝不读取目录外文件。
  - 限制单方案最多解析 64 个角色文件，每个文件复用 `CurParser` / `AniParser`（单文件 ≤ 10 MB、单图 ≤ 1024 px）。

### 4. 向后兼容的多角色光标包数据模型
- **选择**：
  - 在 `CursorLibrary.swift` 中保持 `library.json` 的 `[LibraryEntry]` 顶层结构不变，为 `LibraryEntry` 新增向后兼容的可选字段：
    - `packID: UUID?`
    - `packName: String?`
    - `schemeName: String?`
    - `role: CursorRole?`（单文件条目为 `nil`，与 `CursorRole.arrow` 同样视为可应用到系统箭头）
  - 原子批量入库 `CursorLibrary.addPackEntries(...)`：先将方案内所有有效角色的数据写入临时文件并完成校验，若有效角色为 0 则清理临时文件且不修改 `library.json`；若有至少 1 个有效角色则一次性移动到位并原子写回 `library.json`。
  - 重复条目处理：同一包内若多个角色共用同一光标文件，优先保留最高优先级角色（含 `Normal Select` 时保持可应用）；若与库中既有条目 SHA-256 相同，保留现有条目及其已保存的热点校准偏移且绝不将原本可应用的单文件/箭头降级为不可应用，并在导入结果中注明“已保留现有条目与校准”。
- **理由**：扩展可选字段无需数据库迁移，旧版 `library.json` 零成本平滑解码；同时保留 `LibraryEntry` 的既有 `id` / `hotspotX` / `hotspotY` 契约，`HotspotCalibrationView` 与 `CursorPlaygroundView` 无需重写即可直接试玩和校准包内的每一个角色。

### 5. 多方案选择与可解释导入结果 UI（IMP-05）
- **选择**：
  - 在 `CursorController` 中新增 `@Published var pendingSchemeSelection: PendingFolderSchemeSelection?`（触发 `SchemePickerSheet`）、`@Published var importReport: ImportReport?`（展示本次导入的成功/部分成功/失败摘要与逐项明细）与 `@Published private(set) var isImporting = false`（耗时导入时展示非阻塞“正在解析…”反馈）。
  - 导入结果状态必须同时用 **语义图标 + 文字标签**（如“导入成功”“部分成功”“导入失败”）表达，不单靠颜色；列表项可键盘聚焦并提供 `accessibilityLabel` 供 VoiceOver 朗读。
  - 边栏与检查器中对非 `Normal Select` 角色展示角色中文标签（如“文本选择 / IBeam”“链接选择 / Hand”），主操作区将“应用到系统箭头”置灰并显示“已保存，MVP 暂不应用”，同时保持“校准热点…”与实时试玩舞台完全可用。

## Risks / Trade-offs

- **[真实 Windows `Install.inf` 写法五花八门（非标准槽位或缺少 `Schemes` 行）]** → 先严格支持标准 `Control Panel\Cursors\Schemes` 15–17 槽位语法，并补充常见 `[Strings]` 键名回退（仅当标准 `Schemes` 段缺失且存在明确 `[Scheme.Cur]` / `[Strings]` 角色键时启用）；若仍无法安全映射则明确提示“无法识别方案或角色映射”而不猜测。
- **[非标准 ANSI 编码（日文 Shift-JIS / 韩文 EUC-KR 等）导致方案名乱码]** → 优先尝试 UTF-8/UTF-16/GB18030/Windows-1252，若解码结果异常或为空，对方案名回退为文件夹名、对无法解码的字段使用可读占位并在结果报告中提示，绝不崩溃。
- **[同一指针包导入多达 15 个角色使边栏列表变长]** → 边栏按 `packName` / 角色徽标清晰标识来源，并保留现有搜索框实时按文件名/包名/角色名过滤，MVP 阶段不引入复杂多级树形折叠以免过度设计。
- **[引擎受限模式下的导入一致性]** → 文件夹解析与入库完全不调用 `CursorEngine`，确保引擎禁用时仍可完整解析、入库、试玩与校准，仅禁用系统应用按钮。
