## Context

Linux Xcursor 文件格式公开且紧凑：16 字节文件头（`"Xcur"`、headerSize=16、version、ntoc），随后每个 TOC 项 12 字节（type、subtype=nominalSize、position），图像块以 36 字节头开头（headerSize=36、type=`0xfffd0002`、subtype、version=1、width、height、xhot、yhot、delayMs），紧跟 `width * height * 4` 字节小端预乘 ARGB（内存序 BGRA）像素。

## Goals / Non-Goals

**Goals:**
- 零第三方依赖、纯 Swift 实现 `XcursorParser`、`XcursorThemeImporter` 与公共 `CapeParser.encodeAniFromFrames`。
- 严格安全边界：使用 `resolvingSymlinksInPath().standardizedFileURL` + 尾随 `/` 前缀比对防止符号链接穿越与相似前缀目录绕过；跳过非常规文件与循环符号链接；限制单主题扫描文件数 ≤ 512、总解码像素 ≤ 64M、编码产物 ≤ 10 MB。
- 静态多尺寸 `.cur` 编码保留每个尺寸各自的 `(xhot, yhot)`；动画 Xcursor 优先选择最接近 32–48 px 的尺寸组编码为逐帧 `.ani`（所有帧 `jiffies >= 1`）。

**Non-Goals:**
- 不自动解包 `.tar.gz` / `.tar.xz` 压缩包（用户解压后直接拖入主题目录即可）。
- 不跨目录解析 `index.theme` 中的 `Inherits=` 父主题继承字段。

## Decisions

- **像素格式与安全钳制**：Xcursor 小端序像素 `[B, G, R, A]` 钳制 `r/g/b <= a` 后构建 `CGImage`（`byteOrder32Little | premultipliedFirst`）。
- **静态 vs 动画与尺寸选择**：按 `nominalSize` 分组；若目标清晰组仅 1 帧，则收集各尺寸单帧（优先 1x/2x/3x 标准组合，超出 10 MB 产物限制时自动剔除超大尺寸）编码为多倍率 `.cur`；若存在多帧，优先取最接近 32–48 px 的尺寸组调用 `encodeAniFromFrames` 编码为 `.ani`。
- **同物理文件多别名去重**：扫描目录后先按 `CursorRole.priority` 排序再对规范物理路径去重，确保高优先级角色（如 `.arrow`、`.hand`）优先保留。
- **单文件与文件夹探测**：文件夹无 `Install.inf` 时自动探测 Xcursor 主题；单文件若前 4 字节为 `Xcur`，先转码为 `.cur`/`.ani` 数据并生成对应扩展名虚拟 URL 再走入库查重。
