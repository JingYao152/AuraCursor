## Purpose

为 AuraCursor 提供完全离线、零网络请求的内嵌浅/深色极简 SVG 矢量 Starter 光标套装，消除首次启动的空库冷启动门槛，让用户开箱即可体验试玩舞台、1x/2x/3x 矢量渲染与深浅色方案自动切换。

## ADDED Requirements

### Requirement: 离线内嵌浅/深色 SVG 矢量 Starter 套装
`BuiltinStarterPacks.all` MUST 提供 `Aura Studio Light` 与 `Aura Studio Dark` 两套完整矢量光标包，每套至少包含 `.arrow`、`.ibeam`、`.hand`、`.cross`、`.sizeAll` 五个原生角色；每个内置 SVG MUST 通过 `SvgParser.parse` 校验、具备有效界内热点（`needsCalibration == false`），并能成功渲染 1x/2x/3x 多倍率图像。

#### Scenario: 所有内置 Starter SVG 均可无错解析且热点有效
- **WHEN** 遍历 `BuiltinStarterPacks.all` 中的全部光标条目并调用 `SvgParser.parse` 与 `renderMultiScale`
- **THEN** 所有条目均解析成功、热点在有效画布范围内且 1x/2x/3x 渲染尺寸符合逻辑尺寸比例

### Requirement: 空状态与菜单一键载入及去重保护
用户 MUST 可在空状态舞台与工具栏菜单中一键载入单个或全部内置 Starter 套装；重复点击载入时 MUST 通过既有 SHA-256 去重保留现有条目与用户自定义校准，不得产生重复脏条目，且载入操作 MUST 不自动修改系统光标（除非用户主动开启“拖入后自动应用”之外的显式应用）。

#### Scenario: 空状态点击一键载入内置套装后立即进入试玩舞台
- **WHEN** 用户在空光标库状态下点击“载入内置浅/深色矢量套装”
- **THEN** 两套矢量光标包按分组入库并自动选中箭头光标进入试玩舞台，同时保持系统光标默认不变
