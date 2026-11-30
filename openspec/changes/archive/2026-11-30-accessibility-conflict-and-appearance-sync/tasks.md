## 1. 辅助功能冲突检测、缩放安全封装与偏好/会话扩展

- [x] 1.1 新增 `spike/Sources/AuraCursorCore/AccessibilityPointerDetector.swift`：使用 `CFPreferences` 只读同步检测 `cursorFill`/`cursorOutline`（含 `r/g/b/alpha` 偏离与非有限数过滤，支持字典注入单测）及系统设置深链（含降级 URL）
- [x] 1.2 更新 `spike/Sources/AuraCursorCore/UserPreferences.swift`：新增 `appearanceAutoSwitchEnabled`、`lightSchemeID`、`darkSchemeID`（向后兼容解码）与光标缩放 `[1.0, 3.0]` 钳制辅助函数
- [x] 1.3 更新 `spike/Sources/AuraSpike/CursorEngine.swift`：公开 `currentCursorScale()` 与 `setCursorScale(_:)`（钳制 `[1.0, 3.0]`）
- [x] 1.4 更新 `app/Sources/CursorSessionStore.swift`：新增可选持久化字段 `originalSystemCursorScale: Float?`
- [x] 1.5 更新 `app/project.yml`：将 `AccessibilityPointerDetector.swift` 加入 `AuraCursor` target 源文件列表

## 2. 外观 KVO 监听与控制器状态机隔离

- [x] 2.1 更新 `app/Sources/SystemLifecycleObserver.swift`：在 `NSApp` 就绪后安全注册 `NSApp.effectiveAppearance` KVO（`bestMatch` 判定、0.3s 防抖、`lastObservedIsDark` 去重、`deinit` 显式 `invalidate()`）
- [x] 2.2 更新 `app/Sources/CursorController.swift`、`CursorController+AppRules.swift` 与 `CursorController+Preferences.swift`：
  - 在 `runHealthCheck()` 与 `onAppDidBecomeActive` 自动重检辅助功能颜色冲突
  - 首次修改缩放时保存 `originalSystemCursorScale`，退出/重置/崩溃启动恢复时无损还原
  - 实现外观自动切换（崩溃恢复期与全系统默认态静默；`activeAppRule` 覆盖态仅更新 `baselineEntriesByRole` 与 `sessionState`；`exitActiveAppRuleOverride` 补充 `needsCalibration` 保护；`deleteSavedScheme` 清理悬挂绑定；启动恢复直接对齐当前外观）

## 3. 桌面端与菜单栏界面

- [x] 3.1 更新 `app/Sources/ContentView.swift` 与 `MenuBarView.swift`：展示辅助功能颜色冲突排障横幅（含降级深链按钮与手动路径说明）、光标缩放快捷档位与“还原初始缩放”入口，以及“方案”菜单中的“浅/深色自动切换”配置子菜单

## 4. 单元测试与端到端构建验证

- [x] 4.1 新增 `spike/Tests/AuraCursorCoreTests/AccessibilityAndAppearanceTests.swift`，覆盖默认黑填白边无误报、自定义颜色与半透明 Alpha 冲突检出、非有限值过滤、缩放范围钳制与外观偏好向后兼容持久化
- [x] 4.2 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate accessibility-conflict-and-appearance-sync --type change` 确认全部通过
