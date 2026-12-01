## 1. 控制器活跃/上一套方案状态追踪

- [x] 1.1 在 `app/Sources/CursorController.swift` 新增 `activeSavedSchemeID`、`previousSavedSchemeID` 及 `activeSavedScheme` / `previousSavedScheme`
- [x] 1.2 在 `app/Sources/CursorController+Preferences.swift` 更新 `applySavedScheme(_:)`、`deleteSavedScheme(id:)` 并新增 `switchToPreviousSavedScheme()`

## 2. 菜单栏快捷增强

- [x] 2.1 更新 `app/Sources/MenuBarView.swift`：顶部展示当前方案与外观联动状态、新增“切回上一套方案”按钮、原生 `Picker` 方案高亮及外观联动/全局热键开关

## 3. 验证、同步主 Spec、归档与提交

- [x] 3.1 运行 `swift test --disable-sandbox`、Debug / Release `xcodebuild` 与 `openspec validate menubar-quick-switcher --type change`
- [x] 3.2 同步主 Spec、归档并按主题提交到 Git
