## Context

用户库数量增多后，平铺列表和单次逐个角色应用会增加操作成本。本变更以纯 Swift JSON 持久化实现偏好设置与命名方案快照，零第三方依赖、零网络请求。

## Goals / Non-Goals

**Goals:**
- `AuraPreferences` 默认关闭 `autoApplyOnDrop`，保持既有安全默认值（PRD 0.4 节）。
- `SavedCursorScheme` 保存 `[CursorRole.rawValue: UUID]` 映射，支持跨包混搭方案与整包方案；切换时增量清理多余旧角色并注册目标角色，最后统一刷新一次 CGS。
- 侧边栏分组视图与筛选条件即时响应，且与搜索框组合过滤。

**Non-Goals:**
- 不做云同步或在线方案市场。

## Decisions

- 将 `AuraPreferences`（`preferences.json`）与 `SavedCursorSchemeStore`（`schemes.json`）保存在 `~/Library/Application Support/AuraCursor/` 下，采用原子写入（`.atomic`）。
- 切换命名方案时，先清理当前已应用但不在目标方案中的角色，再应用目标方案中可读且已校准的角色，确保系统光标状态与方案完全一致。
