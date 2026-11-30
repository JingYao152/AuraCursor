## Purpose

补强 Linux Xcursor 二进制解析、主题目录扫描以及 PNG/GIF 媒体转码路径的安全边界，防御字节区间重叠放大、超大文件预分配内存峰值、外部符号链接读取与非法文件名字符。

## ADDED Requirements

### Requirement: Xcursor 块区间非重叠与 TOC 边界校验
`XcursorParser.parseAndConvert` MUST 校验每个图像块的起始偏移 `position >= headerSize + tocBytes`，并跟踪所有已解析图像块的字节区间 `[position, pixelStart + pixelBytes)`；若任意两个块存在字节区间重叠，MUST 拒绝并返回 `XcursorError.invalidImage`。

#### Scenario: 拒绝不同起始偏移但字节区间重叠的恶意 Xcursor
- **WHEN** 恶意 Xcursor 文件包含两个不同 `position` 但像素区间互相重叠的图像块，或块偏移落入 TOC 表内部
- **THEN** `XcursorParser.parseAndConvert` 抛出错误拒绝解析，不产生放大解码

### Requirement: Xcursor 主题导入读取前大小与符号链接预检
`XcursorThemeImporter.importTheme` MUST 在调用 `Data(contentsOf:)` 前通过文件元数据校验单文件体积不超过 `XcursorParser.maxFileBytes`（20 MB）；`parseIndexThemeName` MUST 校验 `index.theme` 真实路径位于主题目录内、为普通文件且体积不超过 64 KB，超限或越界时安全回退为文件夹名。

#### Scenario: 拦截外部符号链接 index.theme 与超限磁盘文件
- **WHEN** 主题目录中的 `index.theme` 是指向目录外部的符号链接，或光标文件体积超过 20 MB
- **THEN** 导入器忽略越界 `index.theme` 并回退为目录名，同时在读入内存前跳过超限文件

### Requirement: 媒体转换输出文件名清洗
`MediaCursorConverter.convert` MUST 清洗 `baseName` 中的路径分隔符（`/`、`:`）与首尾空白，防止生成非法虚拟文件名。

#### Scenario: 包含斜杠与冒号的媒体基名被安全清洗
- **WHEN** 调用 `MediaCursorConverter.convert` 传入包含 `/` 或 `:` 的 `baseName`
- **THEN** 返回的 `fileName` 不包含 `/` 或 `:`，且保留正确扩展名（`.cur` 或 `.ani`）
