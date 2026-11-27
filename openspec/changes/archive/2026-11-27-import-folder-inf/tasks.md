## 1. AuraCursorCore 角色模型与只读 INF 解析器

- [x] 1.1 在 `spike/Sources/AuraCursorCore/` 新增 `CursorRole.swift`，定义 Windows 标准指针角色枚举（含 `arrow` / Normal Select、`help`、`appStarting`、`wait`、`cross`、`ibeam`、`handwriting`、`no`、`sizeNS`、`sizeWE`、`sizeNWSE`、`sizeNESW`、`sizeAll`、`upArrow`、`hand`、`pin`、`person`）、中文显示名、`isApplicableInMVP` 标识与 Codable 序列化
- [x] 1.2 在 `spike/Sources/AuraCursorCore/` 新增 `InfParser.swift`，实现纯 Swift 只读 `Install.inf` 解码（UTF-8 / UTF-16LE 含无 BOM / GB18030 / Windows-1252）、`[Strings]` 变量展开、单/多方案识别、15–17 槽位角色映射与安全忽略未知/安装段逻辑
- [x] 1.3 在 `spike/Sources/AuraCursorCore/` 新增 `FolderPackImporter.swift`，实现根目录大小写不敏感 `Install.inf` 查找（含 INF 自身常规文件/非符号链接与 ≤ 1 MB 限制）、无 INF 明确错误提示、路径穿越（`..`）/绝对路径/UNC/`%TEMP%`/目录外符号链接拦截、子目录大小写不敏感解析以及复用 `CurParser` / `AniParser` 的批量文件解析与结构化 `FolderImportOutcome` 输出
- [x] 1.4 在 `spike/Tests/AuraCursorCoreTests/` 新增 `InfFolderPackTests.swift`，覆盖单方案、多方案、子目录、大小写 `INSTALL.INF`、INF 符号链接与超 1 MB 拒绝、UTF-16LE（带/无 BOM）、ANSI、缺文件、损坏文件、`..\..\` 路径穿越、绝对路径、目录外符号链接、无 INF 文件夹与含危险命令段 INF（38 个单元测试全通过）

## 2. 工程配置与多角色光标库向后兼容扩展

- [x] 2.1 更新 `app/project.yml`，将 `CursorRole.swift`、`InfParser.swift`、`FolderPackImporter.swift` 加入 `AuraCursor` 目标源码列表，运行 `cd app && xcodegen generate` 确认工程生成无误
- [x] 2.2 扩展 `app/Sources/CursorLibrary.swift`：为 `LibraryEntry` 增加可选 `packID`、`packName`、`schemeName`、`role` 字段（保持旧版 `library.json` 100% 向后兼容），新增原子批量入库 `addPackEntries(...)`，保护重复条目的已有热点校准且绝不降级既有可应用性（同包多角色共用文件优先保留 `Normal Select`）

## 3. 控制器导入管线与多方案/结果汇总状态管理

- [x] 3.1 升级 `app/Sources/CursorController.swift`：允许 `importOne`/导入队列接收目录并调用 `FolderPackImporter`，新增 `isImporting` 进度状态、`pendingSchemeSelection`（多方案待选）、`importReport`（区分成功/部分成功/失败、缺失 Normal Select 提示与下一步建议），确保非 `Normal Select` 角色无法误应用到系统箭头且引擎受限时仍可完整导入与预览

## 4. 桌面工作台交互、多方案选择与结果汇总界面

- [x] 4.1 更新 `app/Sources/ContentView.swift` 的文件选择面板（允许同时选择 `.cur` / `.ani` 文件与文件夹）、拖拽覆盖层文案与解析中进度反馈条
- [x] 4.2 新增 `app/Sources/SchemePickerSheet.swift`（多方案选择毛玻璃弹窗）与 `app/Sources/ImportReportView.swift`（结构化导入结果汇总视图，区分成功/部分成功/失败，同时使用文字+图标语义并支持键盘焦点与 VoiceOver）
- [x] 4.3 更新 `ContentView.swift` 的边栏行（展示包名/角色标签、支持按包名与角色名搜索）与底部检查器操作栏（非 `Normal Select` 角色禁用应用按钮并显示“已保存，MVP 暂不应用”）

## 5. 全量构建与实机/语料验证

- [x] 5.1 运行 `cd spike && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` 与 `cd app && xcodegen generate && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug -derivedDataPath build build`，确认全量单测（38/38）与构建零报错（`BUILD SUCCEEDED`）
- [x] 5.2 实机验证关键文件夹导入场景：有效单方案文件夹、多方案选择、缺文件部分成功、越界路径拦截、无 INF 提示、非箭头角色试玩/校准且不可应用、重复导入保留既有校准
