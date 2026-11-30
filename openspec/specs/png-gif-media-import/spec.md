# png-gif-media-import Specification

## Purpose
允许用户直接拖入或选择 `.png` 静态图与 `.gif` 动图，通过系统原生 `ImageIO` 在解码前完成元数据防炸弹预检并零依赖转换为标准 `.cur`（支持高清 1x/2x 多倍率）与 `.ani` 动画光标入库。

## Requirements

### Requirement: `.png` 与单帧 `.gif` 安全转换为多倍率 `.cur` 光标
核心转换层 MUST 先读取 `ImageIO` 元数据校验文件大小（≤ 10 MB）与原始尺寸（≤ 1024 px），再解码并输出标准 `.cur` 字节流（产物 ≤ 10 MB）；边长超过 64 px 的高分 PNG 或单帧 GIF MUST 自动等比生成逻辑 32 pt（1x）与 64 px（2x）表征（短边保底 ≥ 1 px），默认热点设为 `(0, 0)` 并在导入结果提示建议校准。

#### Scenario: 拖入高分透明 `.png` 自动生成 1x/2x 光标
- **WHEN** 用户拖入一张 128×128 透明背景 `.png` 图标
- **THEN** `MediaCursorConverter` 先通过元数据校验尺寸，再生成包含 32×32（1x）与 64×64（2x）表征的标准 `.cur` 并以 `.cur` 扩展名入库，默认热点为 `(0, 0)` 且结果提示建议校准热点

#### Scenario: 拖入单帧 `.gif` 自动按静态 `.cur` 入库
- **WHEN** 用户拖入仅含 1 帧的 `.gif` 文件
- **THEN** 转换器将其作为静态图像封装为标准 `.cur` 入库

#### Scenario: 解码前拒绝超限、像素炸弹或损坏的 `.png` / `.gif` 文件
- **WHEN** 输入非图像数据、空文件、超过 10 MB、帧数超过 200 或文件头声明宽高超过 1024 px 的 `.png` / `.gif` 文件
- **THEN** 转换器在解码像素前即返回明确可读的中文错误并拒绝导入，不发生内存飙升、不崩溃、不产生半成品条目

### Requirement: 多帧 `.gif` 动图逐帧提取并转换为标准 `.ani` 动画光标
核心转换层 MUST 提取多帧 `.gif` 中的全部动画帧及每帧真实延迟（限制 ≤ 200 帧、单帧 ≤ 1024 px，超过 48 px 时等比缩放至最大边 48 px 并统一画布对齐），使用 `autoreleasepool` 控制内存并编码为 ≤ 10 MB 的标准 RIFF `ACON` `.ani` 光标，直接兼容 Live Cursor Playground 与 CGS 动画注册。

#### Scenario: 导入多帧 `.gif` 保留帧数与逐帧延迟
- **WHEN** 用户拖入一个包含 4 帧、每帧延迟 100ms 的 `.gif` 动图
- **THEN** 转换器生成可被 `AniParser` 正确解析的 4 帧 `.ani` 文件并以 `.ani` 扩展名入库，总时长约 0.40s，可在试玩区播放并应用到系统光标
