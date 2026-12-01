## Purpose

为 AuraCursor 中的任意静态或动画光标提供纯 CoreGraphics 的非破坏性外观着色与柔和阴影调节，保持原始光标文件与热点坐标不变，并打通实时试玩、系统级应用与 `.cape` 导出。

## ADDED Requirements

### Requirement: 纯 CoreGraphics 非破坏性着色与阴影管线
`CursorVisualEffect.apply(_:to:frameCount:)` MUST 在保持输入图像尺寸、透明背景与热点坐标不变的前提下，对不透明区域按 `.sourceAtop` 混合指定着色与柔和阴影；对多帧垂直 sprite sheet（`frameCount > 1`），MUST 按帧裁剪独立渲染，防止阴影跨帧溢出；当 `effect.isIdentity` 为真时 MUST 原样返回图像。

#### Scenario: 着色仅影响非透明像素且多帧 sprite sheet 帧间不串影
- **WHEN** 对包含透明边缘的单图或多帧垂直 sprite sheet 应用红色着色与柔和阴影
- **THEN** 原完全透明区域仍保持透明（不含未预期色块），不透明像素呈现目标色调，且输出尺寸与输入完全一致

### Requirement: 外观效果持久化、实时试玩、热刷新与 .cape 导出
`LibraryEntry.visualEffect` MUST 以可选字段向后兼容旧版 `library.json`；用户在 `CursorInspectorBar` 切换着色预设或阴影开关后，`CursorPlaygroundView` 试玩舞台 MUST 即时生效，若当前条目正应用于系统光标则 MUST 实时重新注册，导出 `.cape` 时 MUST 保留调色与阴影结果。

#### Scenario: 切换着色预设后试玩与已应用系统光标即时同步
- **WHEN** 用户选中光标并在检查器点击“钴蓝”调色点或开启“柔和阴影”
- **THEN** 效果持久化至 `library.json`，试玩舞台与当前已应用角色同步更新，点击“原色”可无损还原
