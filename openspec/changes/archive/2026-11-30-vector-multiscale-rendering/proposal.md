## Why

AuraCursor 已完成 Public Beta 的全部 8 个切片，但目前仅支持位图 `.cur`/`.ani` 且采用“最大源图单倍缩放”的过渡渲染策略，在 2x Retina / 5K 显示器上放大 32×32 位图光标容易发虚，且与 MaCursor 相比尚未建立产品级差异化（见 `docs/PRD.md` 第 4.1、5.1 节与 `docs/mvp-prioritization.md` 第 7 节）。

v1.1 首个变更 `vector-multiscale-rendering` 引入**纯 Swift 零依赖 SVG 矢量光标解析/渲染引擎**与 **1x / 2x / 3x 多倍率 CGS 注册流水线**：
1. 让用户可直接拖入 `.svg`（单文件、多文件或 `.zip` 内散文件）作为高清晰度矢量光标，在 1x / 2x / 3x Retina 显示器上原生按矢量光栅化，彻底消除低分辨率锯齿与模糊。
2. 升级现有多尺寸 `.cur`（如同时内嵌 32×32 与 64×64 位图的包）的 CGS 注册管线，自动打包匹配的多倍率位图切片传入 `CGSRegisterCursorWithImages`，同时保持热点坐标在 1x/2x/3x 下精确一致。

## What Changes

- 新增纯 Swift 零依赖矢量引擎 `spike/Sources/AuraCursorCore/SvgFile.swift`（`SvgParser`、`SvgDocument`、`SvgRenderer`）：
  - 基于原生 `XMLParser`（禁用外部实体 XXE、拒绝 `<script>` / `<foreignObject>` / 外部网络或本地 URL 引用），限制单文件 ≤ 2 MB、元素总数 ≤ 2000。
  - 支持常见光标矢量图元（`<path>` 含完整 `M/L/H/V/C/S/Q/T/A/Z` 命令、`<rect>`、`<circle>`、`<ellipse>`、`<line>`、`<polyline>`、`<polygon>`、`<g>` 嵌套、`transform` 变换、基础样式与 `<linearGradient>` / `<radialGradient>`）。
  - 支持从 `<svg>` 读取可选热点属性（`data-hotspot-x` / `data-hotspot-y` 或 `hotspot-x` / `hotspot-y`），缺省默认为 `(0, 0)` 并支持在热点校准器中按逻辑点精确微调。
  - 原生按 **1x / 2x / 3x** 三个倍率光栅化生成清晰 `CGImage` 切片（`renderMultiScale(logicalSize:)`）。
- 新增多倍率切片组装逻辑（`MultiScaleCursorImages`），统一为：
  - `.svg`：生成原生 `[1x, 2x, 3x]` 矢量光栅化切片；
  - 多尺寸 `.cur`：选取 1x 基准尺寸并自动匹配包内 2x / 3x 原生位图切片（若仅单尺寸则按高画质缩放补充 2x 切片）；
  - 通过 `CursorEngine.apply(...)` 的 `additionalSheets` 一并注册到 macOS CGS 系统光标。
- 在 `app/Sources/` 中打通 `.svg` 全链路支持：
  - `CursorAsset` 新增 `.svg(SvgFile, logicalSize: Int)`；
  - `LibraryEntry` 新增向后兼容可选字段 `logicalSize: Int?`（用于持久化用户为 `.svg` 选择的逻辑显示尺寸，如 `24 / 32 / 48 pt`）；
  - `ContentView.swift` 支持拖入与文件选择器选择 `.svg`，在检查器展示 `矢量 · 1x/2x/3x` 或 `多倍率` 徽标，并为 `.svg` 条目提供逻辑尺寸切换（切换后若已应用则立即刷新系统光标）；
  - `CursorPlaygroundView.swift` 与 `HotspotCalibrationView.swift` 使用多倍率 `NSImage` 呈现清晰矢量预览与热点校准；
  - `ZipPackImporter.swift` 扩展散文件发现支持 `.svg` 矢量光标。
- 新增 `spike/Tests/AuraCursorCoreTests/SvgFileTests.swift`，覆盖图元渲染、路径命令、变换、渐变、1x/2x/3x 像素尺寸与非空像素校验、可选热点读取，以及 XXE / `<script>` / 超限 / 畸形 XML 等安全负向用例。

## Capabilities

### New Capabilities
- `vector-multiscale-rendering`: 定义零依赖纯 Swift SVG 矢量光标安全解析、1x/2x/3x 多倍率矢量光栅化、多尺寸 `.cur` 多倍率切片组装及逻辑尺寸持久化规范。

### Modified Capabilities
- `desktop-glass-shell`: 新增 `.svg` 拖拽/选择导入、矢量与多倍率状态徽标展示，以及 `.svg` 逻辑显示尺寸（24 / 32 / 48 pt）切换能力。

## Impact

- **核心模块 (`spike/Sources/AuraCursorCore/`)**：新增 `SvgFile.swift`；更新 `ZipPackImporter.swift`。
- **单元测试 (`spike/Tests/AuraCursorCoreTests/`)**：新增 `SvgFileTests.swift`。
- **桌面应用 (`app/Sources/`)**：更新 `CursorLibrary.swift`、`CursorController.swift`、`ContentView.swift`、`CursorPlaygroundView.swift`、`HotspotCalibrationView.swift`、`app/project.yml`。
- **架构边界**：保持零第三方依赖、零 WebKit、零网络请求、零 TCC 权限、不修改用户源文件。
