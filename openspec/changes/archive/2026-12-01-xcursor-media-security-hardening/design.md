## Context

在既有 `XcursorFile.swift` 与 `MediaCursorConverter.swift` 上执行定向安全加固，不改变公开 API 签名与正常主题/媒体的解析行为。

## Decisions

1. **字节区间重叠检测**：在 `XcursorParser.parseAndConvert` 中维护 `occupiedRanges: [Range<Int>]`，每个图像块先校验 `position >= headerSize + tocBytes`，计算出 `chunkEnd = pixelStart + pixelBytes` 后，校验不与任何已有区间相交（`existing.overlaps(candidateRange)`）再继续分配像素缓冲。
2. **磁盘读取前元数据预检**：在 `XcursorThemeImporter.importTheme` 读取文件前检查 `resourceValues(forKeys: [.fileSizeKey]).fileSize`，超限直接记录跳过原因；`parseIndexThemeName` 复用 `rootPrefix` 边界检查并限制 `index.theme` 体积 ≤ 65,536 字节。
3. **媒体基名清洗**：`MediaCursorConverter.convert` 将 `baseName` 的 `/` 和 `:` 替换为 `_` 并修剪空白，空字符串回退为 `"media-cursor"`。
