## Why

macOS 光标生态（Mousecape / MaCursor）广泛使用 `.cape` 方案文件作为交换格式。支持直接拖拽导入社区 `.cape` 方案，并将 AuraCursor 中已校准、多倍率光栅化的指针包或当前已应用方案导出为 `.cape`，能够实现跨工具生态互通并满足 `docs/mvp-prioritization.md` 中的 v1.1 候选规划。

## What Changes

- 新增纯 Swift、零依赖的 `.cape` 解析与编码模块（`CapeFile.swift`）：
  - 安全解析 Mousecape/MaCursor XML/Binary `.plist` 格式 `.cape` 文件，校验大小（≤ 50 MB）、光标数量（≤ 64）、尺寸（≤ 1024 px）与帧数（≤ 500）上限，并将各键映射到 `CursorRole`。
  - 将提取出的静态（含 1x/2x/3x 多表征）与动画（垂直 sprite sheet）光标无损封装为标准 32-bit BGRA `.cur` 与 RIFF `.ani` 字节流，使导入后的条目直接兼容既有预览舞台、热点校准与 CGS 应用管线。
  - 实现 `.cape` 方案导出器（`CapeExporter`），将用户校准后的热点、1x/2x PNG 表征（含 `.svg` 矢量光栅化切片）与动画帧打包导出为标准 XML `.cape` 文件。
- 在 `CursorController`、`ContentView` 中集成 `.cape` 拖拽/文件选择器导入与 `NSSavePanel` 导出入口（支持导出当前指针包或当前已应用全部角色）。

## Capabilities

### New Capabilities
- `cape-scheme-exchange`: 支持 Mousecape / MaCursor 兼容的 `.cape` 光标方案导入与导出，含安全边界校验、多倍率/动画转换与校准热点保留。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/CapeFile.swift`（新增）
- `spike/Tests/AuraCursorCoreTests/CapeFileTests.swift`（新增）
- `app/project.yml`、`app/Sources/CursorController.swift`、`app/Sources/CursorController+Cape.swift`（新增）、`app/Sources/ContentView.swift`
