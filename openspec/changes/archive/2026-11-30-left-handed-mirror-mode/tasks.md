## 1. 镜像变换核心、角色规则与偏好向后兼容

- [x] 1.1 更新 `spike/Sources/AuraCursorCore/CursorRole.swift`：新增 `shouldMirrorInLeftHandedMode: Bool`（仅对 `.arrow`/`.help`/`.appStarting`/`.hand`/`.handwriting`/`.pin`/`.person` 返回 `true`，明确排除 `.sizeNWSE`/`.sizeNESW` 与对称角色）
- [x] 1.2 新增 `spike/Sources/AuraCursorCore/CursorMirrorTransform.swift`：实现 `CursorMirrorTransform.flipHorizontally(_:)` 与按逻辑宽度计算的 `mirroredHotspot(_:logicalWidth:)`
- [x] 1.3 更新 `spike/Sources/AuraCursorCore/UserPreferences.swift`：实现自定义 `init(from decoder:)` 向后兼容解码并新增 `isLeftHandedMode: Bool`（默认 `false`）
- [x] 1.4 更新 `app/project.yml`：将 `CursorMirrorTransform.swift` 加入 `AuraCursor` target 源文件列表

## 2. 控制器注册边界与安全刷新集成

- [x] 2.1 更新 `app/Sources/CursorController.swift`：`registerCursorToSystem` 仅在 `preferences.isLeftHandedMode && role.shouldMirrorInLeftHandedMode` 时镜像主图、附加切片与逻辑热点，并更新 `AppliedCursorExpectation`
- [x] 2.2 更新 `app/Sources/CursorController+Preferences.swift`：新增 `setLeftHandedMode(_:)`，以 `allowSnapshotCreation: false` 刷新当前已应用的方向性角色，不破坏 `baselineEntriesByRole`、`sessionState` 与 `activeAppRule`

## 3. UI 开关、试玩缓存键与校准提示

- [x] 3.1 更新 `app/Sources/CursorPlaygroundView.swift`：为 `CursorSignature` 新增 `isMirrored: Bool`，同步镜像 `CursorAssetPreviewView`、`loupeOverlayCard` 准星与真实悬停光标
- [x] 3.2 更新 `app/Sources/HotspotCalibrationView.swift`、`ContentView.swift` 与 `MenuBarView.swift`：提供“左撇子镜像模式”开关，并在开启时于校准面板提示源坐标基准

## 4. 单元测试与端到端构建验证

- [x] 4.1 新增 `spike/Tests/AuraCursorCoreTests/CursorMirrorTransformTests.swift`，覆盖单图与 3 帧垂直 sprite sheet 逐像素翻转/Alpha 校验、逻辑热点重算与边界钳制、`shouldMirrorInLeftHandedMode` 角色白名单，以及旧版 `preferences.json` 向后兼容解码
- [x] 4.2 运行 `swift test --disable-sandbox`、`xcodegen generate`、`xcodebuild`（Debug + Release）及 `openspec validate left-handed-mirror-mode --type change` 确认全部通过
