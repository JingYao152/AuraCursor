## 1. 生命周期与外观 KVO 加固

- [x] 1.1 更新 `app/Sources/SystemLifecycleObserver.swift`：补齐 `didFinishLaunchingNotification` KVO 安装兜底，改用 `DispatchQueue.main.async` FIFO 读取最新外观并引入 `committedIsDark` 防抖提交状态

## 2. 控制器状态机与多特性联动加固

- [x] 2.1 更新 `app/Sources/CursorController.swift`：新增 `pendingBaselineRestoreAfterHealthRecovery` 并在 `runHealthCheck()` 恢复可用后自动补执行延迟基线恢复
- [x] 2.2 更新 `app/Sources/CursorController+AppRules.swift`：补齐校准门禁、失效目标切换主动退出旧规则、CGS 降级退出挂起延迟恢复与基线恢复失败清理/刷新
- [x] 2.3 更新 `app/Sources/CursorController+Preferences.swift`：加固 `setCursorScale`、`restoreOriginalCursorScaleIfNeeded`、`saveCurrentAppliedAsScheme`、`applySavedScheme` 与 `setLeftHandedMode`

## 3. 验证、同步主 Spec、归档与提交

- [x] 3.1 运行 `swift test --disable-sandbox`、Debug / Release `xcodebuild` 与 `openspec validate controller-lifecycle-state-hardening --type change`
- [x] 3.2 同步主 Spec、归档并按主题提交到 Git
