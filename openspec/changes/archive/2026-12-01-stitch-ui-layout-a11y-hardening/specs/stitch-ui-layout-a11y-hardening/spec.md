## Purpose

消除 AuraCursor 在最小窗口尺寸（780×540）下的按钮溢出与横幅挤压问题，统一全部导入格式提示文案与原生菜单选中态，完善侧边栏与检查器的 VoiceOver 无障碍支持，并清除全部 `AuraRadius` 误作间距/内边距的令牌漂移。

## ADDED Requirements

### Requirement: 窄窗口自适应检查器与受控横幅堆叠
`CursorInspectorBar` MUST 通过 `ViewThatFits(in: .horizontal)` 在宽窗口展示完整按钮组、在窄窗口自动将次要操作（整包应用、导出 `.cape`）折叠进溢出 `Menu`，确保主 CTA（应用/校准/恢复）在 `780×540` 下始终完整可点；`FeedbackBannersStack` MUST 在多条横幅同时展示时提供受控最大高度与滚动保护，不得压垮试玩舞台或将检查器顶出视口。

#### Scenario: 780×540 最小窗口下检查器主按钮完整可点击
- **WHEN** 主窗口缩至最小尺寸 `780×540` 且同时存在多个状态横幅与完整操作按钮
- **THEN** 检查器自动折叠次要按钮至溢出菜单，主操作按钮不裁切、不溢出，横幅区受控滚动而不遮挡检查器

### Requirement: 导入文案一致性、原生菜单选中态与无障碍完善
`ContentView` 的工具栏提示、空状态主副文案与全局拖拽浮层 MUST 统一列出全部支持的格式（含 `.png` 与 `.gif`）；浅/深色方案子菜单 MUST 使用原生 `Picker` 绑定替代硬编码 `"✓ "` 字符串；`LibrarySidebarView` 分组头按钮 MUST 具备禁用状态校验、完整 `.accessibilityLabel` 与至少 `22×22` 点击热区；`CursorInspectorBar` 元数据行 MUST 对装饰性 `·` 启用 `.accessibilityHidden(true)` 并合并无障碍朗读节点。

#### Scenario: VoiceOver 与菜单选中态符合原生 macOS 规范
- **WHEN** 用户使用 VoiceOver 浏览侧边栏分组按钮、检查器元数据行或打开浅/深色方案菜单
- **THEN** 图标按钮朗读完整中文语义标签，元数据行不逐个朗读中点，方案菜单展示系统原生勾选标记

### Requirement: 严格令牌语义与 Stitch 设计文档对齐
所有 SwiftUI 视图 MUST 仅将 `AuraSpacing` 用于间距与内边距、仅将 `AuraRadius` 用于圆角（禁止将 `AuraRadius` 传入 `.padding(...)` 或 `spacing:`），侧边栏最小宽度对齐 `.stitch/DESIGN.md` 规定的 `236pt`，检查器卡片圆角统一为 `AuraRadius.md`（`14pt`）。

#### Scenario: 全应用零令牌语义误用且双配置零警告编译
- **WHEN** 执行 Debug 与 Release `xcodebuild` 构建
- **THEN** 0 警告、0 错误通过，所有视图严格遵守 `.stitch/DESIGN.md` 令牌语义
