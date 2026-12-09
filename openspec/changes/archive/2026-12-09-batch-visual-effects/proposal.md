# Proposal: 全局视觉效果预设与批量调色（Batch Visual Effects & Presets）

## Background
AuraCursor 已支持基于 CoreGraphics 的非破坏性染色（`tintHex` / `tintIntensity`）与柔光阴影（`shadowOpacity`），但目前只能在 Inspector 中对当前选中的单个光标逐条修改。用户导入一套 13 角色的指针包后，若想整体换色或统一加柔光阴影，需要重复操作十余次。

## Goals
1. **离线风格预设库（`AuraCursorCore`）**：在 `CursorVisualEffect` 中新增完整风格预设（含配色 + 强度 + 阴影组合，如“赛博青光”、“暖琥珀”、“护眼高对比黄”、“矢量柔光紫”、“曜石投影”、“还原原色”）。
2. **非破坏性批量应用与单步撤销**：支持将当前/所选视觉效果一键应用到**所属指针包全部资源**（分组数 >= 2 时显示）或**当前用户基线已应用的全部系统光标角色**，以及一键批量重置为原色与单步内存撤销；仅更新本地元数据，绝不修改原始源文件，也绝不自动绑定未应用条目到系统角色。
3. **App Rule 隔离、原子刷新与 UX 升级**：批量应用时尊重当前激活的 App Rule 临时覆盖（不覆盖被规则接管的角色，退出规则时从 `CursorLibrary` 重载最新 `visualEffect`）；先预检并批量注册未覆盖角色（`refresh: false`）再单次 `engine.refreshCursor()`，避免屏幕指针闪烁；在 `CursorInspectorBar` 明确区分“风格预设（仅改当前项）”与“批量应用”。

## Non-Goals
- 不引入任何外部图像处理库，仅使用现有 `CursorVisualEffect`（CoreGraphics）。
- 不修改源 `.cur` / `.ani` / `.svg` / `.cape` 磁盘文件。
- 不将尚未应用到系统角色的指针包条目自动绑定至系统光标角色。
