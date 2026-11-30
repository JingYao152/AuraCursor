## Context

针对 Stitch 前端与无障碍专项审查的 P0/P1/P2 结论执行一次性布局、无障碍与令牌收口。

## Decisions

1. **`CursorInspectorBar` 响应式操作栏**：使用 `ViewThatFits(in: .horizontal)` 提供两档布局——宽档平铺全部按钮，窄档把 `应用本包全部角色` 与 `导出 .cape…` 放入 `Menu { ... } label: { Image(systemName: "ellipsis.circle") }`，主 CTA 始终固定显示。
2. **`FeedbackBannersStack` 高度上限保护**：仅在存在活跃横幅时外包 `ScrollView(.vertical, showsIndicators: true)` 并配合 `ViewThatFits(in: .vertical)`（若内容自然高度 ≤ 168pt 则直接贴合高度无多余空白；超过 168pt 时回落至 `frame(maxHeight: 168)` 的滚动视图）。
3. **原生菜单 `Picker`**：浅/深色模式方案子菜单改用 `Picker(..., selection: Binding<UUID?>)` 搭配 `.tag(Optional<UUID>.none)` 与 `.tag(Optional(scheme.id))`，实现原生左列勾选与 VoiceOver 选中态。
4. **严格令牌语义**：将所有 `.padding(AuraRadius.md)` 和 `spacing: AuraRadius.md` 替换为 `AuraSpacing.md` / `AuraSpacing.lg`，侧边栏 `min: 236` 对齐 `.stitch/DESIGN.md`。
