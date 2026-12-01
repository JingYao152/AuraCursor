## Context

`RegisterEventHotKey` 是 macOS 上唯一无需“输入监控/辅助功能”TCC 授权的系统级全局热键 API，符合 AuraCursor 零敏感权限设计红线。

## Decisions

1. **快捷键组合**：采用 `⌘⌥⇧R`（Restore）与 `⌘⌥⇧S`（Switch Scheme），三修饰键组合与系统及主流 IDE 快捷键冲突概率极低。
2. **主线程安全回调**：Carbon 事件回调接收 `EventHotKeyID.id`，通过 `DispatchQueue.main.async` 派发至 `@MainActor` 的 `CursorController` 方法。
3. **生命周期清理**：`GlobalHotkeyManager.setEnabled(false)` 与 `deinit` 均执行 `UnregisterEventHotKey` + `RemoveEventHandler`，并在 `app/project.yml` 链接系统 `Carbon.framework`。
