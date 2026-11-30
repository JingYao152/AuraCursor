## 1. 纯 Swift `.png` / `.gif` 转换核心

- [x] 1.1 新增 `spike/Sources/AuraCursorCore/MediaCursorConverter.swift`：实现 `MediaConvertError`、`MediaConversionResult` 与 `MediaCursorConverter`（解码前 `ImageIO` 元数据尺寸/帧数预检、>64px PNG 及单帧 GIF 转 1x/2x `.cur`、多帧 GIF 在 `autoreleasepool` 下统一画布对齐并转 ≤10MB `.ani`、极端长宽比保底 `>= 1 px`）
- [x] 1.2 更新 `app/project.yml`：将 `MediaCursorConverter.swift` 加入 `AuraCursor` target 源文件列表

## 2. 应用层导入入口集成

- [x] 2.1 更新 `app/Sources/CursorController.swift`：在单文件与批量导入中识别 `.png` / `.gif`，转换为 `.cur` / `.ani` 数据并使用对应扩展名虚拟 URL 原子入库与查重，导入结果提示建议校准热点
- [x] 2.2 更新 `app/Sources/ContentView.swift`：`NSOpenPanel` 允许选择 `.png` 与 `.gif`，更新拖拽引导文案

## 3. 单元测试与端到端构建验证

- [x] 3.1 新增 `spike/Tests/AuraCursorCoreTests/MediaCursorConverterTests.swift`，覆盖小图/高分 PNG（128×128 与极端长宽比）转 `.cur`、单帧 GIF 转 `.cur`、多帧 GIF 转 `.ani` 帧数与延迟校验以及超限/损坏负向用例
- [x] 3.2 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate png-gif-media-import --type change` 确认全部通过
