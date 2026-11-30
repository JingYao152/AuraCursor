## Context

在 Public Beta 阶段，AuraCursor 已经具备完整的 CGS 核心三角色闭环（`CursorEngine.apply` 已支持传入 `additionalSheets: [CGImage]` 注册多倍率图像数组，例如 `.ani` 已在传入 2x 放大切片）。v1.1 首个变更将其升级为真正的矢量 + 多倍率渲染管线：

- `.svg` 直接经纯 Swift 解析器转成矢量 AST，按 1x / 2x / 3x 分别在对应像素尺寸的 `CGContext` 中光栅化，无需第三方依赖或 `WKWebView`。
- 多尺寸 `.cur`（常见 Windows 高分包同时包含 32×32、48×48、64×64 或 128×128）不再只取最大一张单图，而是选取合适的逻辑 1x 基准图并自动配对 2x / 3x 原生位图切片注册到 CGS。

## Goals / Non-Goals

**Goals:**
- 纯 Swift + `Foundation.XMLParser` + `CoreGraphics` 实现安全、离线、确定性的 SVG 解析与 1x/2x/3x 矢量光栅化。
- 严格把 SVG 作为不可信输入处理：禁用 XXE（`shouldResolveExternalEntities = false`）、拒绝 `<script>` / `<foreignObject>` / 外部 `http(s)://` / `file://` 引用、限制文件体积 ≤ 2 MB、元素总数 ≤ 2000、嵌套深度 ≤ 64、单次光栅化像素边长 ≤ 512 px。
- 热点坐标系保持统一：所有热点均以逻辑点（1x 坐标系 `[0, logicalWidth) × [0, logicalHeight)`）存储与展示；当用户切换 `.svg` 逻辑显示尺寸（如从 32 pt 切到 48 pt）时，按比例保持物理视觉位置并持久化到 `LibraryEntry`。
- Live Cursor Playground 使用包含 1x/2x/3x `NSBitmapImageRep` 的多表征 `NSImage`，确保舞台试玩与系统级光标在 Retina / 5K 屏幕上同样锐利。

**Non-Goals:**
- 本次不包含 Lottie JSON 动画矢量渲染（Lottie 需独立时间轴/关键帧插值器，列为后续 v1.1 独立变更 `lottie-vector-cursors`）。
- 本次不做 SVG 图形编辑、改色器或 `.svg` 导出。
- 不支持 SVG 滤镜（`<filter>` / 高斯模糊）、`<text>` 字体渲染或内嵌 `<style>` 复杂 CSS 选择器（遇到不支持标签安全忽略而不崩溃）。

## Decisions

### 1. 纯 Swift `XMLParser` + `CoreGraphics` 而非 `WKWebView`
- **决定**：使用 `Foundation.XMLParser` 构建轻量不可变 `SvgDocument` AST，再用 `CGContext` 渲染为 `CGImage`。
- **理由**：
  - 避免 `WKWebView` 带来的主线程异步等待、隐藏进程开销、JavaScript/网络攻击面以及在 `swift test` 无头环境下不可测的问题。
  - 光标 SVG 图形结构简洁（路径、几何形状、分组变换、实色与线性/径向渐变），纯 CoreGraphics 渲染在 1ms 内完成且 100% 可在 `swift test` 中断言像素与尺寸。

### 2. SVG 逻辑尺寸与热点映射模型
- **决定**：
  - 解析 `<svg>` 的 `viewBox`（若缺失则回退 `width`/`height`，再缺省回退 `0 0 32 32`）。
  - 默认逻辑光标尺寸 `defaultLogicalSize`：若 `<svg>` 显式指定了 16–64 之间的 `width`/`height` 则取其最大边（向上取整，保持纵横比）；若为常见图标画板（如 128/256/512/1024），自动归一化默认逻辑边长为 **32 pt**，防止导入一个 `viewBox="0 0 512 512"` 的图标直接变成半屏巨型光标。
  - 检查器为 `.svg` 提供逻辑尺寸预设档位（`24 / 32 / 48 pt`）与 `16–64 pt` 自定义步进微调，保存到 `LibraryEntry.logicalSize`。
  - 若 `<svg>` 带有 `data-hotspot-x` / `data-hotspot-y`（或 `hotspot-x` / `hotspot-y`），按 `viewBox` 坐标换算到逻辑尺寸；否则默认 `(0, 0)`（贴合绝大多数箭头光标，可直接应用，随时可在校准器中微调并持久化）。

### 3. CGS 多倍率注册（1x / 2x / 3x）
- **决定**：
  - `.svg`：`SvgRenderer.renderMultiScale(logicalSize:)` 生成 `[img1x, img2x, img3x]`（像素尺寸分别为 `1×`、`2×`、`3×` 逻辑尺寸），传入 `engine.apply(key:spriteSheet:size:hotspot:frameCount:1, frameDuration:0, additionalSheets: [img2x, img3x], ...)`。
  - `.cur`：在 `CurFile` 上新增 `multiScaleRepresentations()`：
    - 若包内存在多尺寸（例如 32×32 与 64×64），选取逻辑基准图（优先 32–48px，若均更大则取最小图作为基准或最大图），匹配最接近 `2×` 与 `3×` 像素尺寸的原生位图作为 `additionalSheets`；
    - 若仅含单尺寸且边长 ≤ 64px，保持原图作为 1x 并由 `engine.scaled(..., factor: 2)` 补充 2x 切片。
- **验证点**：CGS 回读校验（`matchesCurrentCursor`）继续以逻辑 `size`、`hotspot` 与 `frameCount` 为准，确保与现有休眠唤醒/显示器变化监听完全兼容。

## Risks / Trade-offs

- **风险**：少数复杂矢量 SVG 使用了 `<use>`、`<clipPath>`、`<filter>` 或外部 CSS `<style>` 类名，纯 CoreGraphics 解析器无法 100% 还原所有 W3C SVG 2 特性。
  - **缓解**：实现光标 SVG 高频特性（完整 `<path>` 含弧线 `A/a`、基本形状、`<g>` 嵌套与 `transform` 矩阵、内联 `style`、颜色、透明度和 `<linearGradient>`/`<radialGradient>`）；对未支持的装饰性标签安全跳过并确保至少有可绘制图元，否则返回可读中文错误提示“该 SVG 未包含可渲染的矢量路径或图形”。
- **风险**：`CGSRegisterCursorWithImages` 在不同 macOS 版本上对 3 组图像数组（1x + 2x + 3x）的接受度需实机确认。
  - **缓解**：若 3x 切片注册报错，自动降级为 `[1x, 2x]` 或 `[1x]` 并记录脱敏诊断日志，遵循 fail closed 原则。
