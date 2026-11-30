## 1. 窄窗口布局与横幅堆叠修复（P0）

- [x] 1.1 更新 `app/Sources/CursorInspectorBar.swift`：引入 `ViewThatFits` 响应式操作栏、优化元数据行收缩与 VoiceOver 合并、修正 `AuraRadius.md` 误用与圆角令牌
- [x] 1.2 更新 `app/Sources/FeedbackBannersStack.swift`：通过 `ViewThatFits(in: .vertical)` + `ScrollView` 为多横幅堆叠提供 `168pt` 上限保护

## 2. 文案、菜单选中态、无障碍与令牌语义收口（P1 / P2）

- [x] 2.1 更新 `app/Sources/ContentView.swift`：统一支持格式文案、浅/深色方案菜单改用原生 `Picker`、侧边栏 `min: 236` 并修正 `AuraRadius.md` 内边距误用
- [x] 2.2 更新 `app/Sources/LibrarySidebarView.swift`：补齐分组整包应用 `.disabled` 门禁、双图标按钮 `.accessibilityLabel` 与 `22×22` 热区
- [x] 2.3 清理 `CursorPlaygroundView.swift`、`FirstLaunchDisclosureView.swift`、`AppRulesSheet.swift` 与 `.stitch/DESIGN.md` 中的令牌语义对齐

## 3. 回归构建、验证、归档与提交

- [x] 3.1 运行 `swift test --disable-sandbox`、Debug / Release `xcodebuild` 与 `openspec validate stitch-ui-layout-a11y-hardening --type change`
- [x] 3.2 同步主 Spec、归档并按主题提交到 Git
