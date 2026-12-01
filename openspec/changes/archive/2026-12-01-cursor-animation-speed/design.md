## Context

基于既有 `AniFile.makeSpriteSheet` 与 `LibraryEntry` 可选字段模式，非破坏性实现动画播放倍速调节，不修改原始 `.ani` 文件字节。

## Decisions

1. **核心数学与安全钳制**：`AniFile.clampedSpeed` 限制范围 `[0.25, 4.0]`，UI 预设为 `[0.5, 0.75, 1.0, 1.5, 2.0]`；单帧最小时长下限 `1.0 / 120.0` 秒，避免 CGS/Timer 零延迟死循环。
2. **签名防抖与即时预览**：`CursorSignature` 新增 `speedBucket: Int`（`Int((speed * 100).rounded())`），确保倍速变更立刻触发 `CursorPlaygroundHostView.configure` 重建播放计时器。
3. **热刷新已应用光标**：若当前条目正应用于系统光标且 `healthState.canApply`，`updateAnimationSpeed` 取消在途重试并重新调用 `registerCursorToSystem` + `engine.refreshCursor()`。
