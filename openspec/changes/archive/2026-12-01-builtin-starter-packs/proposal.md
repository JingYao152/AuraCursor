## Why

新用户首次启动 AuraCursor 时光标库为空，必须先去外部网站下载 `.cur` / `.ani` / `.cape` 指针包才能体验试玩、热点校准、多角色应用与深浅色自动切换，冷启动门槛偏高。

## What Changes

- 在 `AuraCursorCore` 新增 `BuiltinStarterPacks.swift`，完全离线内嵌两套原创极简 SVG 矢量光标套装：`Aura Studio Light`（浅色高对比）与 `Aura Studio Dark`（深色高对比），每套覆盖 5 个高频原生角色（箭头、文本 I 型、手型、十字精确、移动四向），自带精确热点坐标与 1x/2x/3x 高清渲染支持。
- 新增单元测试 `BuiltinStarterPacksTests.swift`，校验内置全部 SVG 均通过 `SvgParser.parse`、热点有效（无需二次校准）且能正常生成多倍率位图。
- 在 `CursorController+Preferences.swift` 新增 `importBuiltinStarterPack(_:)` 与 `importAllBuiltinStarterPacks()`，接入既有 `library.addPackEntries` 哈希去重机制。
- 在 `ContentView.swift` 空状态舞台与工具栏“生命周期与安全”菜单中提供一键载入入口。

## Capabilities

### New Capabilities
- `builtin-starter-packs`: 离线内置浅/深色极简 SVG 矢量光标套装与一键载入体验。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/BuiltinStarterPacks.swift`
- `spike/Tests/AuraCursorCoreTests/BuiltinStarterPacksTests.swift`
- `app/project.yml`
- `app/Sources/CursorController+Preferences.swift`
- `app/Sources/ContentView.swift`
