## 1. 材质适配层与窗口外壳

- [x] 1.1 在 `app/Sources/` 新增原生毛玻璃材质封装（`GlassSurface.swift`），实现 macOS 15 `.ultraThinMaterial`/`.thinMaterial` 与 `#available(macOS 26.0, *)` Liquid Glass（`.glassEffect` / `.buttonStyle(.glass)`）双代适配及 `accessibilityReduceTransparency` 回退，并通过 `xcodebuild` 编译验证无警告或错误
- [x] 1.2 更新 `app/Sources/AuraCursorApp.swift` 窗口配置为 `.windowStyle(.hiddenTitleBar)`、`.windowToolbarStyle(.unified)` 与默认尺寸 `960 × 640`（最小 `780 × 540`），启动应用验证窗口标题栏融合与缩放边界正常

## 2. 库管理与控制器扩展

- [x] 2.1 在 `app/Sources/CursorLibrary.swift` 新增 `remove(id:)` 方法（删除库内副本文件并原子写回 `library.json`），验证删除后索引与磁盘文件同步移除且不触碰用户源文件
- [x] 2.2 在 `app/Sources/CursorController.swift` 新增 `removeEntry(_:)`（若删除当前已应用条目则先恢复系统光标）、边栏缩略图内存缓存与保存校准后自动重应用逻辑，验证删除已应用条目时系统箭头自动恢复

## 3. 原生毛玻璃分栏工作台

- [x] 3.1 重构 `app/Sources/ContentView.swift` 为 `NavigationSplitView` 布局：左侧毛玻璃边栏展示缩略图、名称、静态/动画标识、已应用徽标、搜索过滤与右键移除菜单，验证空库、多条目过滤与选中切换行为符合 `desktop-glass-shell` 规格
- [x] 3.2 实现主窗口统一工具栏状态胶囊、全局拖拽导入覆盖层、非阻塞重复导入横幅与底部/侧边检查器操作栏（含热点越界优先引导校准），验证拖入 `.cur`/`.ani`/重复文件/不支持的 `.zip` 时反馈准确且不打断当前预览

## 4. Live Cursor Playground（实时光标试玩舞台）

- [x] 4.1 新增 `app/Sources/CursorPlaygroundView.swift` 与 AppKit `NSViewRepresentable` 宿主视图，利用 `NSTrackingArea` 与真实 `NSCursor` 实现静态 `.cur` 与逐帧 `.ani` 悬停试玩，验证鼠标移入舞台切换为选中光标、移出舞台或窗口失焦立即恢复外部光标
- [x] 4.2 在试玩舞台内实现浅色/深色/棋盘格三模式背景切换、模拟按钮与文本区、点击靶心（显示点击涟漪与相对中心像素偏移）以及热点准星/放大镜辅助开关，验证切换背景与点击靶心反馈符合 `live-cursor-playground` 规格

## 5. 热点校准工作台升级

- [x] 5.1 升级 `app/Sources/HotspotCalibrationView.swift`，增加透明棋盘格底纹、可选像素网格、方向键 1px / Shift+方向键 10px 微调、边界钳制与“恢复文件默认”按钮，验证键盘微调、越界钳制与取消不改状态符合 `hotspot-calibration-studio` 规格
- [x] 5.2 在校准工作台内集成即时靶心试点击区并联动保存后自动重应用，验证保存新热点后主舞台试玩光标与已应用的系统箭头同步更新

## 6. 工程生成与端到端验证

- [x] 6.1 运行 `cd app && xcodegen generate` 与 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug -derivedDataPath build build`，确认全量构建通过
- [x] 6.2 使用 `--open` 与 `--apply` 启动参数及真实 `.cur`/`.ani` 样本实机验证：边栏过滤与删除、Playground 静态/动画悬停与靶心点击、键盘校准保存与退出恢复系统箭头全部正常
