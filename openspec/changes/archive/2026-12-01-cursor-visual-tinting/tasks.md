## 1. 核心 CoreGraphics 着色与阴影引擎

- [x] 1.1 新增 `spike/Sources/AuraCursorCore/CursorVisualEffect.swift`（模型、Hex 解析、预设与帧隔离 CoreGraphics 渲染）
- [x] 1.2 新增 `spike/Tests/AuraCursorCoreTests/CursorVisualEffectTests.swift` 单元测试

## 2. 持久化、控制器与全链路透传

- [x] 2.1 更新 `app/Sources/CursorLibrary.swift`：新增 `visualEffect: CursorVisualEffect?` 与 `updateVisualEffect(id:effect:)`
- [x] 2.2 更新 `CursorController.swift`、`CursorController+Preferences.swift` 与 `CursorController+Cape.swift`：全链路透传至 CGS 注册、热刷新与 `.cape` 导出

## 3. 试玩舞台与检查器 UI

- [x] 3.1 更新 `app/Sources/CursorPlaygroundView.swift`：支持 `visualEffect` 实时试玩预览
- [x] 3.2 更新 `app/Sources/CursorInspectorBar.swift`：新增“外观着色”调色点预设与“柔和阴影”开关

## 4. 回归构建、验证、归档与提交

- [x] 4.1 运行 `swift test --disable-sandbox`、`xcodegen generate`、Debug / Release `xcodebuild` 与 `openspec validate cursor-visual-tinting --type change`
- [x] 4.2 同步主 Spec、归档并按主题提交到 Git
