## Why

很多桌面美化玩家与设计师手里直接持有透明背景 `.png` 图标或小尺寸 `.gif` 动图，此前必须借助外部转换网站将其转成 `.cur` 或 `.ani` 才能导入 AuraCursor。参考 `MaCursor` 支持直接拖入 `.gif` 转动画光标的体验，内置零依赖 `.png` / `.gif` 媒体转光标能力可大幅降低自制光标门槛。

## What Changes

- 新增纯 Swift、零依赖的媒体转光标模块（`MediaCursorConverter.swift`）：
  - 利用系统原生 `ImageIO` 先通过 `CGImageSourceGetCount` 与 `CGImageSourceCopyPropertiesAtIndex` 元数据预检文件大小（≤ 10 MB）、单帧尺寸（≤ 1024 px）与帧数（≤ 200 帧），防止解压/像素炸弹 OOM，校验通过后再解码像素。
  - `.png`（及单帧 `.gif`）：边长 ≤ 64 px 保留原始尺寸；边长 > 64 px 自动高质量等比缩放（短边保底 `>= 1 px`）生成逻辑 32 pt（1x）+ 64 px（2x）多倍率 `.cur`，默认热点设为 `(0, 0)` 并在导入结果提示建议校准。
  - 多帧 `.gif`：在 `autoreleasepool` 中逐帧提取图像与真实延迟（优先 `kCGImagePropertyGIFUnclampedDelayTime`，回退 `kCGImagePropertyGIFDelayTime` 与 `0.1s`），统一重绘至等尺寸 RGBA 画布（超过 48 px 时等比缩放到最大边 48 px），复用 `CapeParser.encodeAniFromFrames` 封装为 ≤ 10 MB 的标准 RIFF `.ani`。
- 在 `CursorController` 与 `ContentView` 中开放 `.png` / `.gif` 拖拽与文件选择器导入，转换后以 `.cur` / `.ani` 虚拟文件名入库与查重（避免磁盘存为伪 `.png`/`.gif` 扩展名）。

## Capabilities

### New Capabilities
- `png-gif-media-import`: 零依赖将透明 `.png` 静态图与单帧/多帧 `.gif` 动图安全转换为标准多倍率 `.cur` 与动画 `.ani` 光标入库。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/MediaCursorConverter.swift`（新增）
- `spike/Tests/AuraCursorCoreTests/MediaCursorConverterTests.swift`（新增）
- `app/project.yml`、`app/Sources/CursorController.swift`、`app/Sources/ContentView.swift`
