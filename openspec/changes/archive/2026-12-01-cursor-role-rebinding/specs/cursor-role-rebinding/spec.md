## Purpose

允许用户在光标库侧边栏与底部检查器中，将任意单文件或指针包条目的目标角色重新绑定为 13 个原生 macOS 光标角色之一（或恢复为未指定默认箭头），打通跨格式自由混搭体验。

## ADDED Requirements

### Requirement: 光标条目角色持久化重绑定
`CursorLibrary` MUST 提供 `updateRole(id:role:)` 方法，将指定条目的 `role` 更新为任意 `CursorRole?` 并原子写入 `library.json`；`CursorController.rebindEntryRole(entryID:to:)` MUST 同步刷新当前选中项 `item` 及缓存摘要。

#### Scenario: 将导入的 PNG 光标重绑定为手型角色
- **WHEN** 用户在检查器或侧边栏右键菜单将某 `.png` 转换条目指定为“链接选择（手型）”
- **THEN** `library.json` 持久化保存 `role == .hand`，检查器与侧边栏立即显示手型徽章，且主按钮文案切换为“应用到手型”

### Requirement: 重绑定已应用条目时的系统光标状态一致性
若被重绑定的条目当前正以旧角色 `oldRole` 应用于系统光标且新目标角色与 `oldRole` 不同，`rebindEntryRole` MUST 先安全恢复 `oldRole` 的系统默认光标并同步清理会话与基线记录，避免旧角色映射残留漂移。

#### Scenario: 已应用为箭头的条目改绑为等待光标时自动清理旧箭头态
- **WHEN** 某条目当前正应用于 `.arrow`，用户将其角色改绑为 `.wait`
- **THEN** 控制器恢复 `.arrow` 为系统默认光标并更新会话记录，提示用户可重新点击应用到 `.wait`
