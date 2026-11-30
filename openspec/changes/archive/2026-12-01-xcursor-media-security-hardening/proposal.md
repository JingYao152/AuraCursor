## Why

综合代码与安全审查发现 `XcursorFile.swift` 与 `MediaCursorConverter.swift` 存在三处边界安全缺口：
1. `XcursorParser.parseAndConvert` 仅校验 TOC 起始偏移去重，未校验图像块字节区间 `[start, end)` 重叠以及块起始位置位于 TOC 表之后，恶意构造的不同偏移重叠块可能绕过放大检测。
2. `XcursorThemeImporter.importTheme` 在 `Data(contentsOf:)` 前未预检文件大小（`maxFileBytes`），且 `parseIndexThemeName` 未校验 `index.theme` 是否为外部符号链接或超大文件。
3. `MediaCursorConverter.convert` 未清洗 `baseName` 中的 `/` 与 `:` 字符，与 `XcursorParser` 文件名安全规范不一致。

## What Changes

- 加固 `XcursorParser.parseAndConvert`：校验 `position >= headerSize + tocBytes`，并记录已占用字节区间，拒绝任何字节区间重叠的图像块。
- 加固 `XcursorThemeImporter.importTheme` 与 `parseIndexThemeName`：读取磁盘文件前先通过 `resourceValues(forKeys: [.fileSizeKey])` 校验上限（Xcursor 文件 ≤ 20 MB，`index.theme` ≤ 64 KB），并校验 `index.theme` 真实路径位于主题根目录之内且为普通文件。
- 加固 `MediaCursorConverter.convert`：对 `safeBase` 清洗 `/`、`:` 及前后空白，并补充单元测试覆盖全部边界场景。

## Capabilities

### New Capabilities
- `xcursor-media-security-hardening`: Xcursor 区间重叠防御、磁盘读取前大小/符号链接预检与媒体文件名清洗。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/XcursorFile.swift`
- `spike/Sources/AuraCursorCore/MediaCursorConverter.swift`
- `spike/Tests/AuraCursorCoreTests/XcursorFileTests.swift`
- `spike/Tests/AuraCursorCoreTests/MediaCursorConverterTests.swift`
