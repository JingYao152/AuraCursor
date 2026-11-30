## 1. 纯 Swift `.cape` 解析与导出核心

- [x] 1.1 新增 `spike/Sources/AuraCursorCore/CapeFile.swift`：实现 `CapeError`、`CapeCursorKeyMapper`、`CapeParser`（含安全上限与 `.cur`/`.ani` 编码器）与 `CapeExporter`
- [x] 1.2 更新 `app/project.yml`：将 `CapeFile.swift` 加入 `AuraCursor` target 源文件列表

## 2. 应用层 `.cape` 导入与导出集成

- [x] 2.1 新增 `app/Sources/CursorController+Cape.swift`：实现 `.cape` 文件解析入库、当前指针包导出 `.cape` 与当前已应用方案导出 `.cape`（`NSSavePanel`）
- [x] 2.2 更新 `app/Sources/CursorController.swift`：`processImportQueueAsync` 识别 `.cape` 文件并调用 `importCapeFileIntoBatch`
- [x] 2.3 更新 `app/Sources/ContentView.swift`：文件选择器与拖拽引导支持 `.cape`，并在工具栏菜单及检查器提供“导出为 .cape…”入口

## 3. 单元测试与端到端构建验证

- [x] 3.1 新增 `spike/Tests/AuraCursorCoreTests/CapeFileTests.swift`，覆盖 `.cape` 静态/动画导出与再导入往返、键名映射以及负向安全校验
- [x] 3.2 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate cape-scheme-exchange` 确认全部通过
