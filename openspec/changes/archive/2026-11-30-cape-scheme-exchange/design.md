## Context

Mousecape 与 MaCursor 使用基于 macOS Property List 的 `.cape` 文件封装整套光标方案（顶层含 `CapeName`、`Author`、`Identifier`、`HiDPI`、`Version`、`Cursors` 字典；每个角色键下含 `FrameCount`、`FrameDuration`、`HotSpotX`、`HotSpotY`、`PointsWide`、`PointsHigh` 与 `Representations: [Data]`）。

## Goals / Non-Goals

**Goals:**
- 零第三方依赖：仅使用 Foundation `PropertyListSerialization`、CoreGraphics 与 ImageIO 完成解析与编码。
- 与现有入库模型无缝融合：导入时将 `.cape` 内的静态光标（含多倍率表征）编码为标准 32-bit BGRA `.cur`，将多帧 sprite sheet 动画光标编码为标准 RIFF `ACON` `.ani`，无需改动 `CursorAsset` / `HotspotCalibrationView` / `CursorPlaygroundView`。
- 导出时忠实保留用户校准后的热点，并为 `.svg` 矢量光标导出清晰的 1x 与 2x PNG 表征。

**Non-Goals:**
- 不在 `.cape` 导入中执行任何外部脚本或网络下载。

## Decisions

### 1. 标准 `.cur` / `.ani` 中间编码策略
- **静态光标（`FrameCount == 1`）**：将 `Representations` 中的所有有效 `CGImage`（按宽度升序、过滤异常尺寸）编码为标准 32-bit BGRA + AND mask 的多尺寸 `.cur` 文件，热点按基准逻辑尺寸缩放映射到各尺寸条目。
- **动画光标（`FrameCount > 1`）**：从 `Representations` 选取最清晰的一张垂直 sprite sheet，按 `FrameCount` 均分为 `N` 帧并编码为标准 RIFF `ACON` `.ani`（`anih` + `rate` + `LIST/fram` 内嵌单帧 `.cur`），将 `FrameDuration`（秒）换算为 Windows jiffies（`round(duration * 60)`，最小 1）。

### 2. 导出范围
- 支持从两个入口导出：
  1. 导出当前选中指针包（同 `packID` 下的可应用角色）；
  2. 导出当前已应用到系统的全套光标（从工具栏“生命周期与安全”菜单触发）。

## Risks / Trade-offs

- **动画 sprite sheet 高度非帧数整数倍**：解析时允许微调向下取整或报错拒绝；对有效整数倍切分做严格边界检查，防止越界切片。
