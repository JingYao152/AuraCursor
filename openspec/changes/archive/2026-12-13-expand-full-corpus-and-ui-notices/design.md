# Design: 全 9 格式语料回归测试与菜单栏热键提示 / 录屏知情说明

## 1. 全 9 格式语料回归与安全边界测试架构（`CorpusRegressionTests.swift`）

为保持与既有测试滤波器和基线完全兼容，在 `spike/Tests/AuraCursorCoreTests/CorpusRegressionTests.swift` 中保留原有的 2 个基线测试方法，并扩充统一的 9 格式正向语料与跨格式负向安全测试方法：

### 1.1 正向全 9 格式语料矩阵
1. **`.cur`**（既有 5 样本）：16×16 / 32×32 / 48×48 / 64×64 / 越界热点回退。
2. **`.ani`**（既有 5 样本）：默认帧率、自定义 `rate`、重排 `seq`、6 帧平滑、高速 2 帧。
3. **文件夹 + `Install.inf`**（既有 5 样本 + 新增 GB18030 中文编码文件夹包）：
   - GB18030（`CFStringEncodings.GB_18030_2000`）编码的 `Install.inf`，含中文方案名（如“极光星尘主题”）、`[Strings]` 占位符展开、中文注释与安全忽略 `[RunOnce]` 段。
   - 断言 `encodingName == "GB18030 (ANSI)"`、方案名准确无乱码、核心角色完整导入且 `Install.inf` 与所有光标文件 SHA-256 不变。
4. **`.zip`**（既有 5 样本 + 新增含 `.svg` 矢量包 ZIP）：
   - 验证普通散文件、INF 方案、`__MACOSX` 忽略、混合包及纯 SVG 矢量包 ZIP 解析，断言 `inspection.cleanup()` 后临时目录完全清理、无新增 `AuraCursor-zip-*` 残留目录。
5. **`.cape`（Mousecape 方案多角色多倍率无损往返）**：
   - 使用 `CapeExporter.export` 构造包含静态多倍率（1x 32×32 + 2x 64×64）、多角色（`.arrow`、`.ibeam`、`.hand`、`.sizeNS`）及动态垂直 sprite sheet（`.wait` 3 帧、自定义 `FrameDuration`）的 `.cape` 写入磁盘，并额外构造包含历史键名/S 变体（如 `com.apple.coregraphics.ArrowS`、`PointingHand`、`ResizeNorthSouth`）的 `.cape` 文件。
   - 验证 `CapeParser.parse` 解析后角色映射、热点坐标、1x/2x 多倍率尺寸、动画帧数与时长一致；将解析结果再次经 `CapeExporter.export` 导出并二次 `CapeParser.parse` 验证无损往返（角色数、热点、分辨率、帧数与首帧中心像素 RGBA 一致），且磁盘源 `.cape` SHA-256 100% 不变。
6. **Linux Xcursor（静态多尺寸 + 多帧动画 + 主题目录包）**：
   - 单文件静态多尺寸（24/32/64px，每尺寸独立热点）与非法预乘通道（`r/g/b > a`）安全钳制。
   - 单文件多帧动画（同时含 32px 4 帧与 96px 4 帧，验证优先选择逻辑 32–48px 组并保留延迟转 `.ani`）。
   - 完整 Xcursor 主题包目录（含 `index.theme`、`cursors/` 子目录、同目录别名符号链接 `default -> left_ptr`、`pointer -> hand2`、静态与动画混合角色）以及扁平无 `cursors/` 子目录主题，验证 `XcursorThemeImporter.looksLikeXcursorThemeFolder`、`importTheme` 去重与角色优先级、源文件 SHA-256 不变。
7. **PNG（静态图片转换）**：
   - 覆盖小尺寸（32×32 -> 单尺寸 `.cur`）、高分辨率（128×128 / 256×256 -> 自动生成 32×32 + 64×64 双倍率 `.cur`）、极端宽高比（256×8 -> 非零高度）与带透明通道 PNG，验证 `CurParser.parse` 可正常解码且源 `.png` SHA-256 不变。
8. **GIF（单帧与多帧动图转换）**：
   - 覆盖单帧 GIF（转静态 `.cur`）、多帧正方形与非正方形 GIF（缩放到 ≤48px 转 `.ani`）、变延迟及 0 延迟回退 GIF，验证 `AniParser.parse` 帧数、尺寸、有效 `rateJiffies >= 1` 与总时长，且源 `.gif` SHA-256 不变。
9. **SVG（1x / 2x / 3x 矢量渲染与 ZIP 矢量包）**：
   - 覆盖带线性/径向渐变、`<g transform>`、声明热点 `data-hotspot-x/y` 的 64×64 矢量箭头、512×512 大画布与 SVGO 紧凑圆弧标志、非正方形 `viewBox`，验证 `renderMultiScale` 输出 1x / 2x / 3x 精确像素尺寸且均包含可见非零 Alpha 像素，源 `.svg` SHA-256 不变。

### 1.2 跨格式负向安全边界矩阵与三大严格断言
- **源哈希不变断言**：在写入磁盘样本后记录 `sha256`，每次调用解析/导入器（无论抛错还是部分跳过）后断言 `sha256` 100% 一致。
- **临时目录零泄漏断言**：在测试前后扫描 `FileManager.default.temporaryDirectory` 中所有以 `ZipPackImporter.tempDirectoryPrefix`（`AuraCursor-zip-`）为前缀的目录集合，断言测试结束后无任何新增残留目录。
- **可读中文错误断言**：封装 `assertReadableChineseMessage(_:context:)` 与 `assertThrowsReadableChineseError(_:context:)`，断言 `(error as? LocalizedError)?.errorDescription ?? error.localizedDescription` 非空、包含至少 2 个连续中文字符（`[\u{4E00}-\u{9FFF}]{2,}`），且不包含 `NSCocoaErrorDomain` / `NSPOSIXErrorDomain` / `NSOSStatusErrorDomain` / `CFErrorDomain` / `Error Domain=` / `The operation couldn’t be completed` / `未能完成该操作` 等原始系统兜底串；对返回 `skipped` 的部分跳过场景同样逐条断言 `reason` 为可读中文。
- **跨格式覆盖清单**：
  - `.cur`：空数据、截断头、伪造文本、超大声明尺寸（>1024px）、损坏 DIB。
  - `.ani`：截断头、零帧 `anih`、超限帧数（>500）、损坏 `icon` 帧载荷。
  - `Install.inf` 文件夹：缺 `Install.inf`、超限 `Install.inf`（>1 MB）、外部符号链接 `Install.inf`、路径穿越 `..\outside.cur`、外部符号链接光标、损坏光标文件引用。
  - `.zip`：损坏归档、Zip Slip（`../escaped.cur` 与绝对路径）、ZIP 内符号链接条目、加密 ZIP、纯嵌套 ZIP、条目超限、总解压体积超限、真实高压缩比 DEFLATE Zip Bomb、仅含损坏光标文件的 ZIP。
  - `.cape`：空数据、非法 plist、超过 64 条光标上限、动画 sprite sheet 高度不可整除帧数、损坏 PNG 图像载荷、非有限热点/尺寸与零帧，以及混合包中损坏条目产出可读中文跳过原因。
  - Xcursor：空数据、非法魔数、截断头/TOC/像素区、重叠 TOC 字节区间放大攻击、超限尺寸（2048×32）、超限 TOC 数量、主题目录前缀相似逃逸符号链接、循环符号链接、外部 `index.theme` 符号链接与损坏 Xcursor 文件。
  - PNG / GIF：空数据、伪造非图片文本、截断损坏 PNG/GIF、超限尺寸（1025×32）、超限 GIF 帧数（201 帧 > 200）。
  - SVG：畸形 XML、空图形（含仅 `<defs>` 内图形）、XXE（`<!DOCTYPE>`/`<!ENTITY>`）、`<script>`、`<foreignObject>`、外链 `href="https://..."`、脚本事件属性 `onload`、嵌套过深（>64 层）、元素超限（>2000 个）、文件超限（>2 MB）。

## 2. 应用内知情说明增强（`app/Sources/FirstLaunchDisclosureView.swift`）
- 复用现有 `AuraDesignTokens`（`AuraSpacing`、`AuraRadius`、`AuraPalette`、`AuraSheetHeader`、`.auraGlassCard`、`.auraWindowGlassBackground`）。
- 在 4 条既有说明基础上，以统一 `disclosureRow` 新增第 5 条“录屏与多屏表现说明”：
  - 图标：`\"display.2\"`（系统原生 SF Symbol），配色复用 `AuraPalette.info` 以与信息说明语义对齐。
  - 文案：简明说明 QuickTime 等 macOS 系统截图/录屏合成动态光标时可能显示为多帧拼接静图或回退为系统默认指针的原生限制，以及跨不同 DPI 外接显示器时的系统实时重采样表现；给出录屏、演示或外接投影前通过菜单栏或全局热键一键恢复系统默认光标、结束后再一键切回已保存方案的实用建议。
- 无障碍与小屏适配：为 `disclosureRow` 增加 `.accessibilityElement(children: .combine)` 并将纯装饰图标标记 `.accessibilityHidden(true)`，确保旁白按条目完整朗读；外层通过 `ViewThatFits(in: .vertical)` 在常规屏保持一屏无滚动条清爽呈现，在小屏或大字号下自动回退至 `ScrollView` 防止裁切底部按钮栏。

## 3. 菜单栏方案直达热键提示（`app/Sources/MenuBarView.swift`）
- `MenuBarView` 运行于 `MenuBarExtra(.menu)` 原生系统菜单（`NSMenu`）环境中，因此应使用原生单行文本标签渲染，避免引入在 `NSMenu` 中无法正确呈现的自定义胶囊或复杂 `HStack` 布局，同时绝不借用局部 `.keyboardShortcut` 冒充 Carbon 全局热键。
- 在 `MenuBarView` 中新增辅助方法 `schemeMenuLabel(for scheme: SavedCursorScheme) -> String`：
  - 当 `controller.preferences.globalHotkeysEnabled == true` 且 `let hotkey = scheme.hotkey` 时：
    - 仅当 `controller.hotkeyRegistrationResult.schemeRegistered[scheme.id] == false`（显式注册失败/占用冲突，避免将尚未注册或暂停期的 `nil` 误报为冲突）时，返回 `"\(scheme.name)（\(scheme.roleCount) 角色 · \(hotkey.displayString) 热键冲突）"`；
    - 其他已注册或待同步态，返回 `"\(scheme.name)（\(scheme.roleCount) 角色 · \(hotkey.displayString)）"`。
  - 当全局热键总开关关闭或该方案未绑定直达热键时，保持既有紧凑格式 `"\(scheme.name)（\(scheme.roleCount) 角色）"`。
- `Picker("切换已保存方案", ...)` 的 `.pickerStyle(.inline)` 与选中勾选态保持不变，兼容既有 `menubar-quick-switcher` 规范。
- 严格校验新增注释与文案不触发 `scripts/preflight-release.sh` 的 `TCC_API_PATTERN` 与 `NETWORK_PATTERN` 静态红线。
