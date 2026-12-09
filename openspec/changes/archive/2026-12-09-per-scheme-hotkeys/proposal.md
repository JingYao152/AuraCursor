# Proposal: 方案级直达全局快捷键（Per-Scheme Global Hotkeys）

## Background
在 `customizable-global-hotkeys` 落地后，AuraCursor 已支持自定义“紧急恢复”和“循环切换方案”两条全局热键。但当用户保存了 3 套以上方案（如“日常矢量”、“深色极简”、“游戏高对比准星”）时，通过单一热键按顺序循环仍需多次按键才能切到目标方案。

## Goals
1. **方案模型扩展（`AuraCursorCore`）**：为 `SavedCursorScheme` 新增可选 `hotkey: GlobalHotkeyShortcut?` 字段，保持对旧版 `schemes.json` 的 100% 向后兼容；同名覆盖保存时保留原 `id` 与 `hotkey`，启动时自动清洗与系统热键或跨方案重复的冲突绑定。
2. **双向全局唯一性校验与冲突回滚**：确保任意方案快捷键与全局“紧急恢复 / 循环切方案”快捷键及其他已保存方案之间**双向**绝不冲突；系统占用冲突时自动回滚原绑定并提示。
3. **动态多热键管理（`GlobalHotkeyManager`）**：支持按 `UUID` 动态注册、更新、注销任意数量的方案直达快捷键（基于单调递增 Carbon ID 与零权限 `RegisterEventHotKey`），并与 `isEnabled && !isSuspended` 正交联动；删除方案时自动注销其热键。
4. **复用录制器 UI（`GlobalHotkeysSheet`）**：在现有 `GlobalHotkeysSheet` 新增自适应滚动的“已保存方案直达快捷键”列表，直接复用 `HotkeyRecorderSession` 进行录制、状态展示与清除绑定。

## Non-Goals
- 不引入第三方快捷键库，不使用任何事件监听拦截或辅助功能权限 API。
- 不为单个光标角色（13 角色）分配独立全局热键，聚焦方案级直达。
- 本期不在菜单栏快速切换器（`menubar-quick-switcher`）中追加快捷键角标展示，保持菜单栏紧凑。
