## 1. 偏好字段与单元测试

- [x] 1.1 在 `spike/Sources/AuraCursorCore/UserPreferences.swift` 向后兼容新增 `globalHotkeysEnabled: Bool`（默认 `true`）
- [x] 1.2 在 `spike/Tests/AuraCursorCoreTests/PreferencesAndSchemesTests.swift` 新增旧版 JSON 向后兼容与往返测试

## 2. 零 TCC 全局热键管理器与控制器集成

- [x] 2.1 新增 `app/Sources/GlobalHotkeyManager.swift`（Carbon `RegisterEventHotKey` 注册/反注册与主线程回调）并更新 `app/project.yml` 链接 `Carbon.framework`
- [x] 2.2 在 `CursorController.swift`、`CursorController+Preferences.swift` 与 `ContentView.swift` 接入热键生命周期、`cycleToNextSavedScheme()` 与开关菜单

## 3. 验证、同步主 Spec、归档与提交

- [x] 3.1 运行 `swift test --disable-sandbox`、`xcodegen generate`、Debug / Release `xcodebuild` 与 `openspec validate global-emergency-hotkeys --type change`
- [x] 3.2 同步主 Spec、归档并按主题提交到 Git
