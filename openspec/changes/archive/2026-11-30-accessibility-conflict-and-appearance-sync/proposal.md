## Why

参考 Mousecape 与 MaCursor 社区最常见的高频实机痛点：
1. **辅助功能指针颜色冲突（Mousecape #242）**：当用户在 macOS“系统设置 → 辅助功能 → 显示 → 指针”修改过指针轮廓/填充色时，自定义 CGS 光标往往仅在 Dock 悬停时生效、移出 Dock 即回退，用户极易误以为软件损坏。
2. **光标缩放倍率调节**：高分 4K/5K 屏用户希望直接通过快捷档位微调系统光标大小（`1.0×`–`3.0×`），同时要求退出/重置/崩溃时能无损还原用户原有的系统缩放值（不破坏用户原本在辅助功能里设好的缩放）。
3. **浅色 / 深色系统外观自动切换方案（MaCursor 热门功能 + PRD v1.1 候选）**：跟随 macOS 浅/深色外观在两套已保存方案之间自动切换，且全程零 TCC 权限、不破坏崩溃恢复与按应用临时回退状态机。

## What Changes

- **辅助功能指针颜色冲突只读检测（`AccessibilityPointerDetector.swift`）**：
  - 使用 `CFPreferencesAppSynchronize` + `CFPreferencesCopyAppValue`（规避 `UserDefaults` 进程内缓存滞后，保持只读与零 TCC）检测 `com.apple.universalaccess` 域的 `cursorFill` / `cursorOutline`（同时校验 `r/g/b` 与 `alpha` 偏离 > 0.05 及非有限值过滤）。
  - 在 `runHealthCheck()` 与 `onAppDidBecomeActive` 时自动重检；若存在冲突则展示非阻断排障横幅，提供深链打开系统设置（失败时自动降级打开辅助功能主面板并展示手动路径）。
- **系统光标缩放倍率安全调节与原始缩放恢复**：
  - 在 `CursorEngine` 中封装 `currentCursorScale()` / `setCursorScale(_:)`（钳制 `[1.0, 3.0]`）。
  - 首次由 AuraCursor 修改缩放前，记录并持久化 `originalSystemCursorScale` 到 `session.json`；在 `restoreForTermination`、`resetAndRemoveAll` 与崩溃启动恢复中，仅当曾由 AuraCursor 修改过缩放时还原为 `originalSystemCursorScale`，并支持在菜单中一键“还原初始缩放”。
- **系统浅色 / 深色外观自动切换方案**：
  - 在 `AuraPreferences` 中新增 `appearanceAutoSwitchEnabled`、`lightSchemeID`、`darkSchemeID`（向后兼容解码），删除方案时同步清理悬挂的 `lightSchemeID` / `darkSchemeID`。
  - 在 `SystemLifecycleObserver` 中于 `NSApp` 就绪后注册 `NSApp.effectiveAppearance` KVO（使用 `bestMatch(from: [.darkAqua, .aqua]) == .darkAqua`、0.3s 防抖、`lastObservedIsDark` 去重、`deinit` 显式 `invalidate()`）。
  - 严格状态机隔离：崩溃恢复未确认期间与全系统默认（无自定义光标）状态下不静默接管；处于 `activeAppRule` 临时覆盖态时仅以“存在且已校准”条目更新 `baselineEntriesByRole` 与 `sessionState`（同时补全 `exitActiveAppRuleOverride` 的 `needsCalibration` 校验）；启动恢复时直接按当前外观对齐方案，避免双重注册闪烁。

## Capabilities

### New Capabilities
- `accessibility-conflict-and-appearance-sync`: 辅助功能指针颜色冲突实时只读检测与排障引导、可还原原始倍率的系统光标缩放调节，以及与按应用规则/崩溃恢复严格隔离的浅/深色外观自动切换方案。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/AccessibilityPointerDetector.swift`（新增）
- `spike/Sources/AuraCursorCore/UserPreferences.swift`（新增外观联动字段与缩放钳制）
- `spike/Sources/AuraSpike/CursorEngine.swift`（公开 `currentCursorScale` / `setCursorScale`）
- `app/Sources/CursorSessionStore.swift`（新增可选 `originalSystemCursorScale: Float?`）
- `app/Sources/SystemLifecycleObserver.swift`（`NSApp.effectiveAppearance` 安全 KVO 与防抖）
- `app/Sources/CursorController.swift`、`app/Sources/CursorController+AppRules.swift`、`app/Sources/CursorController+Preferences.swift`、`app/Sources/ContentView.swift`、`app/Sources/MenuBarView.swift`、`app/project.yml`
- `spike/Tests/AuraCursorCoreTests/AccessibilityAndAppearanceTests.swift`（新增）
