## 1. 核心内置矢量套装与单元测试

- [x] 1.1 新增 `spike/Sources/AuraCursorCore/BuiltinStarterPacks.swift`（`Aura Studio Light` 与 `Aura Studio Dark` 两套 5 角色矢量 SVG 光标）
- [x] 1.2 新增 `spike/Tests/AuraCursorCoreTests/BuiltinStarterPacksTests.swift` 并更新 `app/project.yml`

## 2. 控制器与 UI 一键载入入口

- [x] 2.1 在 `app/Sources/CursorController+Preferences.swift` 新增 `importBuiltinStarterPack(_:)` 与 `importAllBuiltinStarterPacks()`
- [x] 2.2 在 `app/Sources/ContentView.swift` 空状态舞台与工具栏菜单接入一键载入入口

## 3. 验证、同步主 Spec、归档与提交

- [x] 3.1 运行 `swift test --disable-sandbox`、`xcodegen generate`、Debug / Release `xcodebuild` 与 `openspec validate builtin-starter-packs --type change`
- [x] 3.2 同步主 Spec、归档并按主题提交到 Git
