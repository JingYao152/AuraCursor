## 1. 公共逐帧编码器与纯 Swift Xcursor 解析核心

- [x] 1.1 更新 `spike/Sources/AuraCursorCore/CapeFile.swift`：新增公共 `encodeAniFromFrames(frames: [(image: CGImage, delay: TimeInterval)], ...)`（确保全帧 `jiffies >= 1`）以及支持每张图独立热点的 `encodeMultiSizeCur(entries:)`
- [x] 1.2 新增 `spike/Sources/AuraCursorCore/XcursorFile.swift`：实现 `XcursorError`、`XcursorRoleMapper`、`XcursorParser`（含 20 MB 输入/10 MB 产物上限、64M 像素预算、预乘钳制、逐尺寸热点 `.cur` 与 32–48 px 优先 `.ani` 编码）与 `XcursorThemeImporter`（含 `index.theme` 解析、`resolvingSymlinksInPath()` + 尾随 `/` 防穿越、512 文件上限与按 `CursorRole.priority` 去重）
- [x] 1.3 更新 `app/project.yml`：将 `XcursorFile.swift` 加入 `AuraCursor` target 源文件列表

## 2. 应用层文件夹与单文件导入集成

- [x] 2.1 新增 `app/Sources/CursorController+Xcursor.swift`：实现 Xcursor 主题文件夹批量导入与单 `Xcur` 文件转码入库（使用 `.cur`/`.ani` 虚拟文件名）
- [x] 2.2 更新 `app/Sources/CursorController.swift`：`processImportQueueAsync` 与 `importSingleFile` 自动识别 Xcursor 主题目录与单 `Xcur` 文件，并兼容 `autoApplyOnDrop`

## 3. 单元测试与端到端构建验证

- [x] 3.1 新增 `spike/Tests/AuraCursorCoreTests/XcursorFileTests.swift`，覆盖静态多尺寸逐尺寸热点、多帧变延迟动画、`delayMs = 0`、TOC 重叠像素放大拒绝、前缀相似目录符号链接逃逸（`/tmp/theme` vs `/tmp/theme-evil`）、循环符号链接与角色优先级去重
- [x] 3.2 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate xcursor-theme-import --type change` 确认全部通过
