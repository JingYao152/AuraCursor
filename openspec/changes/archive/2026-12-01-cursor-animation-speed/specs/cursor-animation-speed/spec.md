## Purpose

为所有动画光标（`.ani`、多帧 GIF 与动画 Xcursor）提供非破坏性的播放倍速调节（`0.5×` – `2.0×`），支持持久化保存、试玩舞台即时预览、已应用系统光标热刷新及 `.cape` 导出透传。

## ADDED Requirements

### Requirement: 动画倍速钳制与帧间隔缩放
`AniFile.clampedSpeed(_:)` MUST 将倍速安全钳制在 `[0.25, 4.0]`（非有限值回退为 `1.0`）；`AniFile.makeSpriteSheet(maxFrames:speedMultiplier:)` MUST 将重采样后的单帧时长按 `duration / clampedSpeed` 缩放且不低于 `1 / 120` 秒。

#### Scenario: 2.0× 倍速使动画单帧时长减半、0.5× 倍速使其加倍
- **WHEN** 对同一个 `AniFile` 分别以 `speedMultiplier: 1.0`、`2.0`、`0.5` 调用 `makeSpriteSheet`
- **THEN** `2.0×` 时的 `frameDuration` 为默认的一半，`0.5×` 时为默认的两倍，帧数与图像像素保持不变

### Requirement: 倍速持久化与全链路实时生效
`LibraryEntry.animationSpeed` MUST 以可选字段向后兼容旧版 `library.json`；用户调整倍速后，`CursorPlaygroundView` 试玩舞台与元数据总时长 MUST 即时刷新，若当前条目正应用于系统光标则 MUST 实时重新注册生效，导出 `.cape` 时 MUST 携带调速后的 `frameDuration`。

#### Scenario: 在检查器切换播放倍速后试玩舞台与系统光标同步更新
- **WHEN** 用户选中一个已应用的动画光标并在检查器点击 `1.5×` 倍速按钮
- **THEN** `library.json` 保存 `animationSpeed == 1.5`，试玩舞台与系统光标均立即按 `1.5×` 播放
