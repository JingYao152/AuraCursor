## Why

Stitch 前端与无障碍专项审查发现以下 P0/P1/P2 问题：
1. `CursorInspectorBar` 在 `780×540` 最小窗口下，底部非折行操作栏最多同时渲染 5 个 `.fixedSize` 按钮，可能横向溢出裁切主按钮；元数据行整行 `.fixedSize` 且未隐藏装饰性 `·`。
2. `FeedbackBannersStack` 在多条横幅同时出现时无高度上限，在 `540pt` 高度下会严重挤压试玩舞台或将检查器顶出视口。
3. `ContentView` 的空状态主提示与拖拽覆盖层漏写 `.png / .gif`；浅/深色方案菜单使用 `"✓ "` 字符串拼接代替原生 `Picker`；侧边栏最小宽度（225）与 `.stitch/DESIGN.md`（236）略有差异。
4. `LibrarySidebarView` 分组头的整包应用按钮缺少 `.disabled(!controller.healthState.canApply)`，且两个纯图标按钮缺少 `.accessibilityLabel` 与最小点击热区。
5. 多处视图将 `AuraRadius.md` 误用作 `.padding(...)` 或 `spacing`，以及残留 `+ 2` 圆角偏移。

## What Changes

- 重构 `CursorInspectorBar.swift`：操作栏采用 `ViewThatFits(in: .horizontal)`，窄宽度自动将次要操作（整包应用、导出 `.cape`）收纳进 `Menu("更多")`，保证主 CTA 始终完整可点；元数据行移除整行 `.fixedSize`、隐藏 `·` 分隔符并合并无障碍节点；修正卡片圆角为 `AuraRadius.md`、内边距为 `AuraSpacing.md`。
- 约束 `FeedbackBannersStack.swift`：为多横幅堆叠增加上限高度与纵向滚动保护（仅在多横幅超出高度时滚动，单条横幅零多余占位）。
- 更新 `ContentView.swift`：统一支持格式提示文案（含 `.png / .gif`），将浅/深色方案绑定改为原生 `Picker`，侧边栏最小宽度对齐 `236`，修正 `AuraRadius.md` 误用为 `.padding(...)`。
- 更新 `LibrarySidebarView.swift`：为分组整包应用按钮补齐 `.disabled(!controller.healthState.canApply)`，为分组双图标按钮补充语义 `.accessibilityLabel` 与 `22×22` 点击热区。
- 清理 `CursorPlaygroundView.swift`、`FirstLaunchDisclosureView.swift`、`AppRulesSheet.swift` 与 `.stitch/DESIGN.md` 中残留的 `AuraRadius.md` 内边距/间距误用。

## Capabilities

### New Capabilities
- `stitch-ui-layout-a11y-hardening`: 窄窗口自适应检查器、受控横幅堆叠、原生菜单选中态、无障碍完善与零令牌语义误用。

### Modified Capabilities
- 无

## Impact

- `.stitch/DESIGN.md`
- `app/Sources/CursorInspectorBar.swift`
- `app/Sources/FeedbackBannersStack.swift`
- `app/Sources/ContentView.swift`
- `app/Sources/LibrarySidebarView.swift`
- `app/Sources/CursorPlaygroundView.swift`
- `app/Sources/FirstLaunchDisclosureView.swift`
- `app/Sources/AppRulesSheet.swift`
