# xcursor-theme-import Specification

## Purpose
为 AuraCursor 提供零第三方依赖的 Linux Xcursor 主题目录与二进制文件（`Xcur`）安全解析与导入能力，打通 GitHub 开源矢量/高分光标主题生态。

## Requirements

### Requirement: 纯 Swift 安全解析 Xcursor 二进制格式
核心解析层 MUST 原生解析标准 `Xcur` 二进制文件（含魔数 `Xcur`、TOC 条目、图像块 `0xfffd0002`、预乘 ARGB 像素、多尺寸表征、逐尺寸独立热点坐标与逐帧延迟），并对输入大小（≤ 20 MB）、编码产物大小（≤ 10 MB）、单帧尺寸（≤ 1024 px）、总帧数（≤ 500）、TOC 数量与总解码像素预算（≤ 64M 像素）执行严格边界校验。

#### Scenario: 解析包含多尺寸静态图与逐帧延迟动画的合法 Xcursor 文件
- **WHEN** `XcursorParser` 解析包含 32×32 与 64×64 两个静态尺寸（各自带精确热点）的 `left_ptr` 文件，或包含 8 帧（支持不同帧延迟）的 `watch` 动画文件
- **THEN** 解析器保留各尺寸精确热点并将静态多尺寸封装为多倍率 `.cur`、动画选取最接近 32–48 px 尺寸组封装为标准 `.ani`（所有帧 `jiffies >= 1`，产物 ≤ 10 MB），且不修改源文件或发起网络请求

#### Scenario: 拒绝损坏、TOC 放大或超限的 Xcursor 输入
- **WHEN** 输入非 `Xcur` 魔数、头部或像素区被截断、宽高超过 1024 px、帧数超过 500、TOC 重叠放大超过像素预算或文件大于 20 MB 的数据
- **THEN** `XcursorParser` 返回明确可读的中文错误，不崩溃、不分配无上限内存

### Requirement: Xcursor 主题目录与单文件导入、角色映射及符号链接安全边界
应用 MUST 支持拖入或选择 Linux Xcursor 主题文件夹（含 `index.theme` / `cursors/` 子目录）以及单个无扩展名 `Xcur` 二进制文件；按标准 X11/freedesktop 名称映射到 `CursorRole` 并按角色优先级去重，使用规范化真实路径加尾随 `/` 前缀严格拒绝越出主题根目录的符号链接、循环符号链接与非常规文件。

#### Scenario: 导入包含 `index.theme` 与 `cursors/` 的完整 Xcursor 主题目录
- **WHEN** 用户拖入包含 `index.theme`、`cursors/left_ptr`、`cursors/hand2`（含指向 `hand2` 的别名符号链接 `pointer`）及 `cursors/watch` 的主题文件夹
- **THEN** 导入器自动读取主题名、按 `CursorRole.priority` 去重映射并原子入库全部有效光标，展示导入结果报告

#### Scenario: 拖入单个无扩展名 Xcursor 二进制文件
- **WHEN** 用户直接拖入单个魔数为 `Xcur` 的二进制文件（如 `left_ptr`）
- **THEN** 应用自动转码为标准 `.cur` 或 `.ani` 并以对应扩展名入库查重，支持直接预览、校准与应用

#### Scenario: 拒绝指向主题目录外部或前缀相似目录的恶意符号链接
- **WHEN** Xcursor 主题 `/tmp/theme/cursors/` 中包含指向 `/etc/passwd`、`/tmp/theme-evil/x` 的符号链接或循环符号链接
- **THEN** 导入器跳过该越界/非法条目并在报告中记录安全跳过原因，绝不读取主题目录外文件或阻塞挂起
