## Why

多数用户日常关闭主窗口、通过顶部菜单栏常驻操作 AuraCursor。当前菜单栏缺少当前激活方案显示、“切回上一套方案”快捷按钮，以及浅/深色外观联动和全局热键的直接开关，仍需频繁打开主窗口。

## What Changes

- 在 `CursorController` 新增 `activeSavedSchemeID` / `previousSavedSchemeID` 状态追踪与 `activeSavedScheme` / `previousSavedScheme` / `switchToPreviousSavedScheme()`，删除方案时同步清理引用。
- 升级 `MenuBarView.swift`：
  - 顶部状态区展示当前生效方案名与浅/深色外观联动状态；
  - 存在上一套方案时提供一键“切回上一套方案”入口；
  - 已保存方案子菜单改用原生 `Picker` 高亮当前生效方案；
  - 新增“跟随系统浅/深色自动切换”与“全局热键（⌘⌥⇧R / ⌘⌥⇧S）”菜单栏直达开关。

## Capabilities

### New Capabilities
- `menubar-quick-switcher`: 菜单栏当前方案高亮、一键切回上一套方案与高频开关直达。

### Modified Capabilities
- 无

## Impact

- `app/Sources/CursorController.swift`
- `app/Sources/CursorController+Preferences.swift`
- `app/Sources/MenuBarView.swift`
