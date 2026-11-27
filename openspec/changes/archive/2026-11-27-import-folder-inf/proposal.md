## Why

AuraCursor 目前已经打通 `.cur` / `.ani` 单文件导入、热点校准与 CGS 生命周期闭环，但用户从网络下载的 Windows 指针包通常以“包含 `Install.inf` 和十余个角色光标文件的文件夹”形态存在。当前 `CursorController.importOne` 直接拒绝文件夹拖入，用户只能手动逐个猜测哪个文件是箭头并分别导入，体验割裂且容易选错角色。

依据 `docs/PRD.md` 与 `docs/mvp-prioritization.md` 的依赖闸门，文件夹 + `Install.inf` 是 `.zip` 容器导入的内层基础能力（IMP-03 / IMP-05）。本变更在 `AuraCursorCore` 中实现安全只读的 `Install.inf` 解析与路径边界校验，并在应用层扩展多角色光标包存储模型与可解释导入结果反馈，为后续 `import-zip-pack` 与公开 Beta 多角色应用奠定基础。

## What Changes

- **新增纯 Swift 只读 `Install.inf` 解析器与角色模型（`AuraCursorCore`）**：识别单方案与多方案 Windows 指针 `Install.inf`，兼容 UTF-8 / UTF-16LE（含/无 BOM）/ ANSI 编码，按 Windows 标准指针槽位映射角色（`Normal Select`、`Text Select`、`Hand` 等），绝不执行 INF、不写注册表、不运行命令。
- **建立文件夹安全扫描与路径边界校验**：在根目录不区分大小写定位 `Install.inf`（缺失时给出明确提示而不递归扫盘），严格拦截 `..` 路径穿越、绝对路径、`%TEMP%` 等外部环境变量及指向目录外的符号链接，同时支持文件夹内的子目录与大小写不敏感文件匹配。
- **扩展本地库以向后兼容方式支持多角色光标包**：在不破坏现有 `library.json` 单文件条目与已保存热点校准数据的前提下，新增光标包（`CursorPack`）与角色（`CursorRole`）元数据；有效角色全部入库，MVP 仅允许应用 `Normal Select`（箭头），其余角色标注“已保存，MVP 暂不应用”但支持在 Live Cursor Playground 试玩与热点校准。
- **新增多方案选择与可解释导入结果汇总（IMP-05）**：当 INF 包含多个方案时弹出方案选择器由用户单选导入；导入完成后展示结构化结果（区分“成功 / 部分成功 / 失败”、方案名、成功/跳过明细、缺失 `Normal Select` 警告与可执行下一步建议），保证失败原子回滚、不产生空条目或半成品，且支持键盘导航与 VoiceOver 语义。
- **保持零网络与引擎解耦**：文件夹导入全程离线本地只读（不修改用户源文件），且在 CGS 引擎不可用降级模式下仍可完整导入、预览与校准。

## Capabilities

### New Capabilities
- `import-folder-inf`: 含 `Install.inf` 的 Windows 指针包文件夹只读解析、安全路径校验、多方案选择、多角色光标包原子入库及可解释导入结果汇总（对应 IMP-03 与 IMP-05）。

### Modified Capabilities
- `desktop-glass-shell`: 扩展桌面工作台拖拽导入与边栏库管理能力——支持拖入文件夹与文件选择器选择文件夹、展示多方案选择弹窗与结构化导入结果汇总、在边栏与检查器中展示指针包角色标识并限制非 `Normal Select` 角色暂不应用到系统箭头。

## Impact

- **受影响代码**：
  - `spike/Sources/AuraCursorCore/`：新增 `CursorRole.swift`、`InfParser.swift`、`FolderPackImporter.swift`；`spike/Tests/AuraCursorCoreTests/` 新增对应的完整正/负向单元测试。
  - `app/project.yml`：将新增的 `AuraCursorCore` 源文件纳入 `AuraCursor` 目标并重新运行 `xcodegen generate`。
  - `app/Sources/CursorLibrary.swift`：向后兼容扩展 `LibraryEntry` 角色/包元数据与原子批量提交（保留既有单文件条目及校准数据）。
  - `app/Sources/CursorController.swift`：接入文件夹拖入与导入管线、多方案待选状态、结构化 `ImportReport` 与解析中进度状态。
  - `app/Sources/ContentView.swift`（及新增子视图如 `ImportReportSheet.swift` / `SchemePickerSheet.swift`）：支持选择文件夹、展示方案选择器、结构化导入结果汇总、边栏包/角色展示及非箭头角色的清晰提示。
- **非目标边界**：本变更暂不实现 `.zip` 解压导入（留待下一个变更 `import-zip-pack` 复用本模块）、不做无 `Install.inf` 文件夹的启发式递归扫描、不应用除 `Normal Select` 外的其余系统光标角色。
