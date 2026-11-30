## 1. 核心安全边界加固

- [x] 1.1 更新 `spike/Sources/AuraCursorCore/XcursorFile.swift`：加入 TOC 后偏移校验、字节区间重叠检测、磁盘文件大小预检与 `index.theme` 符号链接/体积校验
- [x] 1.2 更新 `spike/Sources/AuraCursorCore/MediaCursorConverter.swift`：清洗 `baseName` 中的 `/` 与 `:` 字符

## 2. 单元测试与验证归档

- [x] 2.1 在 `XcursorFileTests.swift` 与 `MediaCursorConverterTests.swift` 中新增对应边界测试
- [x] 2.2 运行 `swift test --disable-sandbox`、`openspec validate xcursor-media-security-hardening --type change`，同步主 Spec、归档并提交到 Git
