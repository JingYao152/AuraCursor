## 1. 核心倍速模型与单元测试

- [x] 1.1 更新 `spike/Sources/AuraCursorCore/AniFile.swift`：新增 `speedPresets`、`clampedSpeed(_:)`、`effectiveTotalDuration(speedMultiplier:)` 与 `makeSpriteSheet(maxFrames:speedMultiplier:)`
- [x] 1.2 在 `spike/Tests/AuraCursorCoreTests/AniFileTests.swift` 新增倍速缩放与非法值钳制单元测试

## 2. 持久化、控制器与全链路透传

- [x] 2.1 更新 `app/Sources/CursorLibrary.swift`：为 `LibraryEntry` 新增向后兼容的 `animationSpeed: Double?` 与 `updateAnimationSpeed(id:speed:)`
- [x] 2.2 更新 `CursorController.swift`、`CursorController+Preferences.swift` 与 `CursorController+Cape.swift`：透传 `animationSpeed` 至 `ImportedCursor`、CGS 注册、热刷新与 `.cape` 导出

## 3. 试玩舞台与检查器 UI

- [x] 3.1 更新 `app/Sources/CursorPlaygroundView.swift`：支持 `animationSpeed` 实时试玩预览与时长显示
- [x] 3.2 更新 `app/Sources/CursorInspectorBar.swift`：为动画光标新增“播放倍速”预设切换行

## 4. 回归验证、同步主 Spec、归档与提交

- [x] 4.1 运行 `swift test --disable-sandbox`、Debug / Release `xcodebuild` 与 `openspec validate cursor-animation-speed --type change`
- [x] 4.2 同步主 Spec、归档并按主题提交到 Git
