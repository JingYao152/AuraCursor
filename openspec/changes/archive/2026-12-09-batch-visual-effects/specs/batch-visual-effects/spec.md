## Purpose

为 AuraCursor 提供离线视觉风格预设以及一键批量染色/阴影/重置/撤销能力，支持作用于整套指针包或全部已应用系统角色，同时保持原始素材文件零修改与 App Rule 覆盖隔离。

## Requirements

### Requirement: 离线视觉风格预设集合
`CursorVisualEffect.stylePresets` MUST 提供包含预设名称与完整 `CursorVisualEffect` 参数（色值、着色强度、阴影透明度）的离线风格预设列表，所有预设色值 MUST 通过 `CursorVisualEffect.normalizedHex` 校验且参数处于合法钳位区间内。

#### Scenario: 预设参数合法性与非破坏性
- **WHEN** 读取 `CursorVisualEffect.stylePresets` 并对测试 `CGImage` 执行 `CursorVisualEffect.apply`
- **THEN** 每个预设的 `tintHex` 均为合法归一化格式（或 `nil`），输出图像尺寸与原始像素比例保持不变

### Requirement: 原子批量元数据更新、App Rule 隔离与系统光标单次刷新
`CursorLibrary` MUST 支持单次原子更新多个 `LibraryEntry` 的 `visualEffect`（去重、无变更跳过写盘）；控制器批量更新整套指针包或全部已应用角色时，MUST 尊重 `hasActiveAppRuleOverride`（仅实时刷新未覆盖的基线角色，退出规则时从库重载最新效果），MUST 执行健康检查与 `makeImportedCursor` 预检，MUST 仅在末尾触发一次 `engine.refreshCursor()`，且不得修改原始源文件或自动绑定未应用条目。

#### Scenario: 一键将视觉效果应用到整套指针包（含局部错误隔离）
- **WHEN** 用户在 Inspector 中选择“将当前效果应用到整套指针包”（组内条目 >= 2）
- **THEN** 同包条目 `visualEffect` 原子更新并持久化（缩略图同步更新），未受 App Rule 覆盖的已应用角色实时生效新外观，源文件哈希保持不变，且单步可撤销
