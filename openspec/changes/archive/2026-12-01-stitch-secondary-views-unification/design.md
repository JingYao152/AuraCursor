## Context

主窗口已通过 `stitch-frontend-refactor` 完成 Stitch 令牌化与模块化拆分。本阶段将同一套设计真源与令牌体系延伸至全部二级视图与弹窗，形成全应用 100% 一致的视觉语言。

## Decisions

1. **新增弹窗与分区组件**：
   - `AuraSheetHeader<Trailing: View>`：统一弹窗顶部的可选图标徽章（`RoundedRectangle(cornerRadius: AuraRadius.sm)`）、主标题、副标题与右侧操作位（如开关/切换按钮）。
   - `AuraSectionHeader<Trailing: View>`：统一分区标题（`subheadline.weight(.semibold)`）与右侧辅助按钮。
   - `AuraStatusDot`：统一状态指示点（含可选实时高亮光晕），供试玩舞台状态胶囊复用。
2. **弹窗背景材质一致性**：为 `AppRulesSheet` 补充 `.auraWindowGlassBackground()`，与其余 3 个弹窗对齐。
3. **菜单栏保持原生系统菜单**：`MenuBarView` 承载于 `MenuBarExtra(.menu)`，由 AppKit 原生渲染，不强行改写为自定义 popover，在 `.stitch/DESIGN.md` 中明确记载该设计决策。
4. **零逻辑改动原则**：所有核心控制器调用、键盘事件监听、热点边界裁剪与 VoiceOver 无障碍标签原样保留。
