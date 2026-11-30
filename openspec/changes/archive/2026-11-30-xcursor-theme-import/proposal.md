## Why

GitHub 上最流行的高分开源光标项目（如 `ful1e5/apple_cursor`、`WhiteSur-cursors`、`Bibata` 等）大多以 Linux Xcursor 主题目录（`cursors/` + `index.theme`）格式分发，包含多尺寸清晰位图、动画延迟与精确热点。支持直接拖入 Xcursor 主题文件夹或单个 Xcursor 二进制文件，能够立即打通整个开源光标生态，且无需用户借助外部脚本转换。

## What Changes

- 在 `AuraCursorCore` 中补齐公共逐帧 `.ani` 编码能力（`encodeAniFromFrames`，支持逐帧不同延迟并钳制 `jiffies >= 1`）以及支持每尺寸独立热点的多尺寸 `.cur` 编码能力。
- 新增纯 Swift、零第三方依赖的 Xcursor 二进制解析与主题目录导入模块（`XcursorFile.swift`）：
  - 解析标准 `Xcur` 二进制头、TOC 表、图像块（`type == 0xfffd0002`）、32-bit 预乘 ARGB 像素（钳制非法 `rgb <= a`）、多尺寸表征、逐尺寸独立热点坐标及动画帧延迟（ms）。
  - 执行严格不可信输入与资源放大防护：单文件 ≤ 20 MB、编码后 `.cur`/`.ani` 产物 ≤ 10 MB（对齐 `CurParser`/`AniParser` 上限）、单帧尺寸 ≤ 1024 px、帧数 ≤ 500、`ntoc` 上限与总像素预算 ≤ 64M 像素、单主题最多扫描 512 个文件、拒绝非普通文件（FIFO/socket/设备）及循环/越出主题根目录的符号链接（使用 `resolvingSymlinksInPath().standardizedFileURL` + 尾随 `/` 前缀校验）。
  - 实现完整的 X11/freedesktop 光标名与 `CursorRole` 映射；同物理文件多别名按 `CursorRole.priority` 排序去重；静态多尺寸优先保留标准倍数组合及各自精确热点，动画优先选择最接近 32–48 px 的尺寸组以避免注册巨型光标。
- 扩展 `CursorController` 文件夹与单文件导入入口：文件夹无 `Install.inf` 时自动探测 Xcursor 主题目录；单文件魔数为 `Xcur` 时先转码为 `.cur`/`.ani` 虚拟文件名再走入库与查重链路。

## Capabilities

### New Capabilities
- `xcursor-theme-import`: 纯 Swift 零依赖解析 Linux Xcursor 主题文件夹与二进制文件，安全映射角色、多尺寸切片、动画帧与逐尺寸热点并原子入库。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/CapeFile.swift`（新增公共 `encodeAniFromFrames` 与逐尺寸热点 `encodeMultiSizeCur` 重载）
- `spike/Sources/AuraCursorCore/XcursorFile.swift`（新增）
- `spike/Tests/AuraCursorCoreTests/XcursorFileTests.swift`（新增）
- `app/project.yml`、`app/Sources/CursorController+Xcursor.swift`（新增）、`app/Sources/CursorController.swift`
