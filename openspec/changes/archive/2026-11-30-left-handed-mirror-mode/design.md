## Context

左撇子用户使用传统左上指向光标时体验不佳，但若在导入阶段改写原始文件会破坏非破坏性原则（PRD 7.3 节）。因此镜像变换作为渲染/注册边界的可逆投影，原始库文件、校准热点与 `.cape` 导出始终保持源坐标系。

## Goals / Non-Goals

**Goals:**
- 在 `CursorRole` 上声明 `shouldMirrorInLeftHandedMode`，排除 `sizeNWSE`/`sizeNESW` 等对角线与对称角色。
- 在 `registerCursorToSystem` 边界统一对启用镜像的角色翻转 `spriteSheet`、`additionalSheets` 与基于逻辑宽度计算的 `hotspot`，并更新 `AppliedCursorExpectation`。
- 在 `AuraPreferences` 实现自定义 `init(from decoder:)` 使用 `decodeIfPresent`，保证旧版 `preferences.json` 平滑迁移。
- 为 `PlaygroundTrackingNSView.CursorSignature` 增加 `isMirrored: Bool`，修复中心热点光标切换镜像时不刷新的问题。

**Non-Goals:**
- 不在 `HotspotCalibrationView` 中倒置源坐标系（开启左撇子模式时仅在顶部展示一行提示“校准基于原始图像坐标，应用时自动水平镜像”）。
- `.cape` 导出保持原始未镜像源坐标系，不把临时左右手偏好烘烤进导出文件。

## Decisions

- **垂直 sprite sheet 镜像**：对整张 `CGImage` 做水平翻转（`translateBy(x: width, y: 0)` + `scaleBy(x: -1, y: 1)`），同时镜像全部帧并保持帧序与高度不变。
- **临时覆盖态安全重注册**：`setLeftHandedMode(_:)` 重注册当前 `appliedEntryIDsByRole` 时传 `allowSnapshotCreation: false`，且不修改 `baselineEntriesByRole`、`sessionState` 与 `activeAppRule`。
