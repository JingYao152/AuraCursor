## 1. 扩展 Stitch 设计真源与复用组件

- [x] 1.1 更新 `.stitch/DESIGN.md`：补充弹窗头尾规范（`AuraSheetHeader` / `AuraSectionHeader`）、状态指示点与菜单栏原生样式说明
- [x] 1.2 扩展 `app/Sources/AuraDesignTokens.swift`：新增 `AuraSheetHeader`、`AuraSectionHeader`、`AuraStatusDot` 与 `AuraPalette.info` / `AuraPalette.crosshair`

## 2. 二级工作台与弹窗视图令牌统一

- [x] 2.1 更新 `app/Sources/CursorPlaygroundView.swift`：接入 `AuraSpacing`、`AuraRadius`、`AuraPalette` 与 `AuraStatusDot`
- [x] 2.2 更新 `app/Sources/HotspotCalibrationView.swift`：接入 `AuraSheetHeader`、`AuraSpacing`、`AuraRadius` 与 `AuraPalette`
- [x] 2.3 更新 `app/Sources/AppRulesSheet.swift`：接入 `AuraSheetHeader`、`AuraSectionHeader`、`AuraBannerCard`、`AuraSpacing`、`AuraRadius`、`AuraPalette` 与 `.auraWindowGlassBackground()`
- [x] 2.4 更新 `app/Sources/ImportReportView.swift`、`app/Sources/FirstLaunchDisclosureView.swift` 与 `app/Sources/SchemePickerSheet.swift`：接入 `AuraBadge`、`AuraSheetHeader`、`AuraSpacing`、`AuraRadius` 与 `AuraPalette`

## 3. 回归验证、同步主 Spec、归档与提交

- [x] 3.1 运行 `swift test --disable-sandbox`、`xcodegen generate`、Debug / Release `xcodebuild` 与 `openspec validate stitch-secondary-views-unification --type change`
- [x] 3.2 同步主 Spec、归档变更并按主题提交到 Git
