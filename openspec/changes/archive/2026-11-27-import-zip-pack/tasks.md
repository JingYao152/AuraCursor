## 1. AuraCursorCore 零依赖安全 ZIP 解压器

- [x] 1.1 在 `spike/Sources/AuraCursorCore/` 新增 `ZipArchiveReader.swift`，实现纯 Swift ZIP Central Directory / Local File Header 解析与基于系统 `Compression` 框架的流式解压（支持 Store 0 / Deflate 8），识别加密标志（bit 0 / AES 99）与 Unix 符号链接属性（`S_IFLNK`）
- [x] 1.2 在 `ZipArchiveReader.swift` 中实现安全边界与编码兼容：拦截 Zip Slip（`..`）、绝对路径（`/`、`C:\`、UNC `\\`）与符号链接；忽略 `__MACOSX/` 与 `.DS_Store`；跳过嵌套 `.zip`（0 层递归）；强制执行 100 MB 总量 / 200 文件数 / 10 MB 单文件 / 异常压缩比实时监控；支持 UTF-8 → GB18030 → CP437 → 序号回退文件名解码与协作式取消回调

## 2. ZIP 自动结构发现与复用 FolderPackImporter

- [x] 2.1 在 `spike/Sources/AuraCursorCore/` 新增 `ZipPackImporter.swift`，管理应用专用临时目录（含启动残留清理与 `defer` 必清保障），实现自动发现 `Install.inf` 目录（根目录/单层包装目录/子目录）与未消费散落 `.cur`/`.ani` 文件，复用 `FolderPackImporter`、`CurParser` 与 `AniParser` 输出结构化检查与导入结果
- [x] 2.2 在 `spike/Tests/AuraCursorCoreTests/` 新增 `ZipPackImporterTests.swift`，覆盖全部 IMP-04 正/负向场景：含 INF 文件夹 ZIP、散文件 ZIP、INF + 散文件混合 ZIP、多方案 ZIP、GBK/CP437 中文名 ZIP、加密 ZIP 拒绝、嵌套 ZIP 跳过与纯嵌套失败、Zip Slip / 绝对路径 / 符号链接拦截、超限/Zip Bomb 中止、取消中止与临时目录零残留断言

## 3. 工程配置与异步可取消导入管线

- [x] 3.1 更新 `app/project.yml`，将 `ZipArchiveReader.swift`、`ZipPackImporter.swift` 加入 `AuraCursor` 目标并链接 `Compression.framework`（及同步 `spike/Package.swift`），运行 `cd app && xcodegen generate` 确认工程生成无误
- [x] 3.2 升级 `app/Sources/CursorController.swift`：将 `.zip` 导入接入异步 `Task` 队列，新增 `cancelActiveImport()` 取消入口、多方案选择期间的临时目录所有权管理与清理、以及整包重复时的“保留现有（含校准）/ 导入副本”支持

## 4. 桌面工作台交互与导入结果呈现

- [x] 4.1 更新 `app/Sources/ContentView.swift`：在文件选择器中启用 `.zip`（`UTType.zip`），更新拖拽引导与空态文案覆盖 `.cur`/`.ani`/文件夹/`.zip`，在“正在解析…”进度条上增加“取消”按钮
- [x] 4.2 更新 `app/Sources/ImportReportView.swift`：支持展示“来自 ZIP”来源标识、INF 方案角色与未关联散文件分组说明，并在全重复场景下提供“导入副本”显式操作按钮（保持文字+图标语义与键盘/VoiceOver 可访问性）

## 5. 全量构建、单测与实机验证

- [x] 5.1 运行 `cd spike && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --disable-sandbox` 与 `cd app && xcodegen generate && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug -derivedDataPath build build`，确认全量单测与构建零报错
- [x] 5.2 实机验证关键 ZIP 导入场景（IMP-04 场景 4.1–4.10）：INF 文件夹 ZIP、散文件 ZIP、混合 ZIP、多方案选择、加密 ZIP 拒绝、嵌套 ZIP 跳过、Zip Slip/符号链接拦截、中文名编码、取消导入、重复导入保留校准，并验证导入后临时目录无残留
