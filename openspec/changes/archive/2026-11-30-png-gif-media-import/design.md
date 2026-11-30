## Context

macOS 原生 `ImageIO` 完整支持 PNG 与 GIF 解码及帧属性读取（`kCGImagePropertyGIFDictionary`）。通过复用 `CapeParser.encodeMultiSizeCur` 及新增的 `CapeParser.encodeAniFromFrames`，可将任意 `.png` / `.gif` 直接转为标准 `.cur` / `.ani` 入库，无需在 `CursorAsset` 中引入额外枚举分支。

## Goals / Non-Goals

**Goals:**
- 零第三方依赖、纯 Swift + ImageIO 实现 `MediaCursorConverter`。
- 解码前通过 `CGImageSourceGetCount` 与 `CGImageSourceCopyPropertiesAtIndex` 预检尺寸（≤ 1024 px）与帧数（≤ 200），杜绝像素炸弹 OOM。
- 转换后使用 `.cur` / `.ani` 虚拟文件名入库与查重，确保 `storedFileName` 与真实二进制格式一致。

**Non-Goals:**
- 不提供像素画笔编辑或抠图去背景功能。
- 本期不在 ZIP 压缩包散文件扫描中额外纳入 PNG/GIF（聚焦直接拖入/选择）。

## Decisions

- **尺寸规范化（三文档统一）**：
  - 静态 PNG / 单帧 GIF：若 `max(w, h) <= 64`，保留原始尺寸生成单尺寸 `.cur`；若 `max(w, h) > 64`，等比缩放（`max(1, Int(round(...)))` 保底）生成最大边 32 px（1x）与 64 px（2x）双表征 `.cur`。
  - 多帧动画 GIF：若 `max(w, h) > 48`，等比缩放到最大边 48 px；所有帧在 `autoreleasepool` 中重绘到统一尺寸的 32-bit RGBA 画布，按每帧真实 `unclampedDelayTime`（下限 0.02s）调用 `CapeParser.encodeAniFromFrames` 编码为 `.ani` 并校验产物 ≤ 10 MB。
- **默认热点策略**：统一设为 `(0, 0)`，导入结果文案明确提示“已从 PNG/GIF 转换，建议通过十字准星校准热点”。
