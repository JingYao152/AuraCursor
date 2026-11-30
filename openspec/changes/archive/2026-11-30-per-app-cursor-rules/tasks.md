## 1. 纯 Swift 规则模型、匹配引擎与持久化核心

- [x] 1.1 新增 `spike/Sources/AuraCursorCore/AppCursorRule.swift`：实现 `AppRuleActionMode`、`AppCursorRule`、`AppCursorRuleConfig`、`AppCursorRulePreset`（含 Windows App、Parallels、VMware、Figma、Blender 一键预设）、`AppCursorRuleEngine` 与 `AppCursorRuleStore`
- [x] 1.2 更新 `app/project.yml`：将 `AppCursorRule.swift` 加入 `AuraCursor` target 源文件列表

## 2. 零 TCC 前台应用监听与控制器状态隔离

- [x] 2.1 更新 `app/Sources/SystemLifecycleObserver.swift`：监听 `NSWorkspace.didActivateApplicationNotification` 并做 150ms 防抖回调（零 TCC 权限）
- [x] 2.2 更新 `app/Sources/CursorController.swift`：引入 `appRuleConfig`、`activeAppRule` 与 `baselineEntriesByRole`，实现规则增删改查、总开关切换、切入匹配应用自动回退/切换、离开自动恢复基准光标，以及退出/手动恢复/重置时的彻底清理

## 3. 桌面端规则管理界面与状态展示

- [x] 3.1 新增 `app/Sources/AppRulesSheet.swift`：提供总开关、已配置规则列表（动作模式/目标选择/启用开关/删除）、运行中应用一键添加、`.app` 选择器添加与推荐预设一键添加
- [x] 3.2 更新 `app/Sources/ContentView.swift` 与 `app/Sources/MenuBarView.swift`：增加“按应用规则”工具栏按钮、菜单栏总开关与管理入口，并在状态胶囊及菜单栏展示当前生效的临时覆盖提示

## 4. 单元测试与端到端构建验证

- [x] 4.1 新增 `spike/Tests/AuraCursorCoreTests/AppCursorRuleTests.swift`，覆盖 Bundle ID 归一化、规则匹配优先级、自身忽略、禁用规则/总开关关闭、推荐预设完整性与本地 JSON 持久化读写
- [x] 4.2 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate per-app-cursor-rules` 确认全部通过
