## Why

左撇子 macOS 用户长期面临系统指针与绝大多数 Windows/开源光标包默认朝左上倾斜导致遮挡视线的问题（参见 `docs/product-exploration-report.md` 及 Mousecape #287 社区反馈），且 `MaCursor` 已将左右手模式列为核心基础体验。通过原生水平镜像与热点自动重算，用户无需手动编辑任何图像文件即可一键把有方向性的静态 `.cur`、动画 `.ani` 或矢量 `.svg` 光标切换为左手朝向。

## What Changes

- 在 `AuraPreferences` 中实现自定义 `init(from decoder:)` 向后兼容解码，并新增持久化字段 `isLeftHandedMode: Bool`（默认 `false`）。
- 在 `CursorRole` 中明确定义 `shouldMirrorInLeftHandedMode: Bool`：仅对具备左右手朝向的角色（`.arrow`、`.help`、`.appStarting`、`.hand`、`.handwriting`、`.pin`、`.person`）启用水平镜像；**明确排除 `.sizeNWSE`、`.sizeNESW`**（防止窗口对角线调整方向反转）以及对称角色（`.ibeam`、`.cross`、`.sizeNS`、`.sizeWE`、`.sizeAll`、`.wait`、`.no`）。
- 新增纯 Swift、零依赖的水平镜像与热点重算工具（`CursorMirrorTransform.swift`）：支持单张 `CGImage`（1x/2x/3x 切片）与垂直多帧 `.ani` sprite sheet 水平翻转，按逻辑宽度精确重算热点横坐标 `mirroredX = clamp(logicalWidth - 1 - hotspot.x, 0, logicalWidth - 1)`。
- 在 `CursorController`、`CursorPlaygroundView`（更新 `CursorSignature` 包含 `isMirrored` 并同步放大镜准星坐标）、`HotspotCalibrationView`（顶部提示源坐标校准）、`ContentView` 与 `MenuBarView` 中集成开关与实时刷新（在 `activeAppRule` 临时覆盖态下切换时不覆写 `baselineEntriesByRole`/`sessionState`，且始终传 `allowSnapshotCreation: false`）。
- `.cape` 导出保持原始未镜像源坐标系（与非破坏性本地库保持一致）。

## Capabilities

### New Capabilities
- `left-handed-mirror-mode`: 全局左撇子水平镜像模式，仅对左右手方向性角色自动翻转静态/多倍率/矢量/动画光标并按逻辑宽度精确重算点击热点，不修改原始库文件。

### Modified Capabilities
- 无

## Impact

- `spike/Sources/AuraCursorCore/CursorRole.swift`（新增 `shouldMirrorInLeftHandedMode`）
- `spike/Sources/AuraCursorCore/UserPreferences.swift`（自定义向后兼容 `Codable` + `isLeftHandedMode`）
- `spike/Sources/AuraCursorCore/CursorMirrorTransform.swift`（新增）
- `spike/Tests/AuraCursorCoreTests/CursorMirrorTransformTests.swift`（新增）
- `app/project.yml`、`app/Sources/CursorController.swift`、`app/Sources/CursorController+Preferences.swift`、`app/Sources/CursorPlaygroundView.swift`、`app/Sources/HotspotCalibrationView.swift`、`app/Sources/ContentView.swift`、`app/Sources/MenuBarView.swift`
