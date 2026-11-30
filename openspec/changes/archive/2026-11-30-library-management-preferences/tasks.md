## 1. 偏好设置与命名方案持久化核心

- [x] 1.1 新增 `spike/Sources/AuraCursorCore/UserPreferences.swift`：实现 `LibraryViewMode`、`LibraryFilterMode`、`AuraPreferences`、`AuraPreferencesStore`、`SavedCursorScheme` 与 `SavedSchemeStore`
- [x] 1.2 更新 `app/project.yml`：将 `UserPreferences.swift` 加入 `AuraCursor` target 源文件列表

## 2. 控制器集成（偏好、拖入自动应用、方案切换）

- [x] 2.1 新增 `app/Sources/CursorController+Preferences.swift`：实现偏好开关持久化、保存/重命名/删除/一键切换 `SavedCursorScheme` 以及 `autoApplyAfterImportIfEnabled` 安全自动应用逻辑
- [x] 2.2 更新 `app/Sources/CursorController.swift`：初始化加载偏好与方案列表，在单文件与批量导入完成后触发 `autoApplyAfterImportIfEnabled`，并在 `resetAndRemoveAll()` 时清理相关运行态

## 3. 桌面端与菜单栏界面升级

- [x] 3.1 更新 `app/Sources/ContentView.swift`：在侧边栏加入视图模式切换（分组/平铺）与快捷筛选栏（全部/可应用/需校准）、按指针包分组列表、工具栏“方案”菜单与“保存当前方案”弹窗，以及“拖入后自动应用”偏好开关
- [x] 3.2 更新 `app/Sources/MenuBarView.swift`：在菜单栏提供已保存方案一键切换子菜单

## 4. 单元测试与端到端构建验证

- [x] 4.1 新增 `spike/Tests/AuraCursorCoreTests/PreferencesAndSchemesTests.swift`，覆盖偏好默认值与持久化、方案保存/更新/删除/去重持久化
- [x] 4.2 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate` 确认全部通过
