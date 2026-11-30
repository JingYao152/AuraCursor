# vector-multiscale-rendering Specification

## Purpose
为 AuraCursor 提供零第三方依赖的安全 `.svg` 矢量光标解析、1x/2x/3x 原生多倍率矢量及高分 `.cur` 光栅化与 CGS 注册，以及 16–64 pt 逻辑显示尺寸配置与热点比例联动。

## Requirements

### Requirement: 零依赖安全 SVG 矢量光标解析
核心解析层 MUST 使用纯 Swift 与原生 `XMLParser` / `CoreGraphics` 解析 `.svg` 矢量光标文件，禁用外部实体（XXE）、拒绝 `<script>` / `<foreignObject>` 与外部资源引用，并对文件大小（≤ 2 MB）与元素数量（≤ 2000）执行硬上限防护。

#### Scenario: 解析包含常见图元、变换与渐变的合法 SVG 光标
- **WHEN** 用户导入包含 `<path>`（含曲线与弧线命令）、`<rect>`、`<circle>`、`<polygon>`、`<g transform=...>` 与 `<linearGradient>` 的合法 `.svg` 文件
- **THEN** `SvgParser` 成功构建矢量文档模型，解析 `viewBox`、规范化默认逻辑尺寸及可选热点属性（`data-hotspot-x` / `data-hotspot-y`），且不发起任何网络请求或修改源文件

#### Scenario: 拒绝恶意、超限或无有效图形的 SVG 输入
- **WHEN** 输入包含 `<script>` 标签、外部实体声明（`<!ENTITY`）、外部 `http://` / `file://` 引用、超过 2 MB、超过 2000 个元素或不包含任何可渲染图形的 `.svg` 文件
- **THEN** `SvgParser` 立即返回明确可读的中文错误并拒绝解析，进程不崩溃、不执行任何脚本、不产生半成品库条目

### Requirement: 1x / 2x / 3x 原生多倍率矢量光栅化与 CGS 注册
渲染与引擎层 MUST 将 `.svg` 矢量文档原生按 1x、2x 与 3x 三个倍率光栅化为清晰抗锯齿 `CGImage` 切片，并在应用到系统核心角色时将多倍率图像数组注册到 CGS；对包含多尺寸位图的 `.cur` 文件也 MUST 自动组装对应的多倍率切片。

#### Scenario: 矢量光标按 1x / 2x / 3x 精确光栅化
- **WHEN** 渲染层对逻辑尺寸为 `W × H` pt 的 `.svg` 执行多倍率光栅化
- **THEN** 输出的 1x、2x、3x `CGImage` 像素尺寸 MUST 严格为 `W × H`、`2W × 2H` 与 `3W × 3H`，且包含有效非透明矢量像素，热点坐标保持在逻辑 `[0, W) × [0, H)` 坐标系内

#### Scenario: 应用多倍率矢量光标或高分 `.cur` 到系统角色
- **WHEN** 用户将 `.svg` 矢量光标或包含多尺寸的 `.cur` 光标应用到系统箭头、文本或手型角色
- **THEN** 应用向 CGS 注册包含多倍率切片的图像数组并在 1 秒内生效；若某系统版本拒绝 3x 切片，自动降级为 1x/2x 切片并记录脱敏日志，不出现空白光标

### Requirement: SVG 逻辑显示尺寸配置与热点联动
应用 MUST 允许用户为已入库的 `.svg` 光标通过预设档位（24 / 32 / 48 pt）或 16–64 pt 自定义数值微调逻辑显示尺寸并持久化到本地库索引；切换逻辑尺寸后热点坐标 MUST 按比例保持相对位置，若该光标当前已应用则立即刷新系统光标。

#### Scenario: 切换已入库 SVG 光标的逻辑显示尺寸
- **WHEN** 用户在检查器中将某个 `.svg` 光标的逻辑尺寸从 `32 pt` 调整为 `48 pt` 或其他 `16–64 pt` 范围内的自定义值
- **THEN** 本地库索引持久化新的 `logicalSize`，预览舞台与放大镜立即按新尺寸重绘清晰矢量图像；若该条目当前已应用到系统光标，系统光标同步更新为新尺寸的 1x/2x/3x 切片
