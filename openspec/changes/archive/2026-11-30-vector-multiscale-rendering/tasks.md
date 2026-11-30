## 1. 纯 Swift 零依赖 SVG 解析与 1x/2x/3x 矢量渲染核心

- [x] 1.1 新增 `spike/Sources/AuraCursorCore/SvgFile.swift`：实现 `SvgError`、`SvgDocument`、`SvgParser`（安全 XMLParser，禁用 XXE，拒绝 `<script>`/`<foreignObject>`/外部引用，≤2MB/≤2000 元素上限，支持 `<path>` 完整命令、基本形状、`<g>` 嵌套、`transform`、基础样式与渐变、可选热点属性）
- [x] 1.2 在 `SvgFile.swift` 中实现 `SvgRenderer`：按 1x / 2x / 3x 原生矢量光栅化生成清晰 `CGImage` 切片（`render(logicalSize:scale:)` 与 `renderMultiScale(logicalSize:)`），并规范化默认逻辑尺寸
- [x] 1.3 在 `spike/Sources/AuraCursorCore/CurFile.swift` 中新增 `multiScaleRepresentations()`，为多尺寸 `.cur` 组装 1x / 2x / 3x 原生位图切片
- [x] 1.4 更新 `spike/Sources/AuraCursorCore/ZipPackImporter.swift` 支持发现并导入 ZIP 内散落 `.svg` 光标文件，并在 `app/project.yml` 中加入 `SvgFile.swift`

## 2. 应用层多倍率管线与逻辑尺寸持久化

- [x] 2.1 更新 `app/Sources/CursorLibrary.swift`：在 `LibraryEntry` 中新增向后兼容字段 `logicalSize: Int?` 与 `updateLogicalSize(id:logicalSize:scaledHotspot:)`
- [x] 2.2 更新 `app/Sources/CursorController.swift`：`CursorAsset` 新增 `.svg(SvgFile, logicalSize: Int, rendered: SvgMultiScaleImages)`，`parseAsset(_:logicalSize:)` 自动识别 SVG，`registerCursorToSystem` 为 `.svg` 注册 `[1x, 2x, 3x]` 切片（失败自动降级 `[1x, 2x]`）并为多尺寸/单尺寸 `.cur` 注册多倍率切片，新增 `updateLogicalSize(_:)` 联动热点比例与系统刷新

## 3. 桌面端矢量预览、校准与交互升级

- [x] 3.1 更新 `app/Sources/CursorPlaygroundView.swift` 与 `app/Sources/HotspotCalibrationView.swift`：为 `.svg` 使用多表征 `NSImage`（1x/2x/3x `NSBitmapImageRep`）实现 Retina/5K 清晰试玩与校准，角标展示 `矢量 · 1x/2x/3x`
- [x] 3.2 更新 `app/Sources/ContentView.swift`：文件选择器与拖拽引导支持 `.svg`，边栏显示 `矢量` 标签，底部检查器为 `.svg` 提供 `24 / 32 / 48 pt` 预设与 `16–64 pt` 自定义步进调节及多倍率状态标识

## 4. 单元测试与端到端构建验证

- [x] 4.1 新增 `spike/Tests/AuraCursorCoreTests/SvgFileTests.swift`，覆盖图元/路径/变换/渐变渲染、1x/2x/3x 像素尺寸与非空像素校验、热点解析、多尺寸 `.cur` 切片组装，以及 XXE / `<script>` / 外部引用 / 空图形负向安全测试
- [x] 4.2 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate vector-multiscale-rendering` 确认全部通过
