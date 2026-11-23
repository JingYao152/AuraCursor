## Context

AuraCursor 当前是一个基于 SwiftUI + AppKit + 私有 CGS API 的 macOS 桌面原型（`app/`），`MACOSX_DEPLOYMENT_TARGET` 为 `15.0`，本机使用 Xcode 26.3（`macosx26.2` SDK）构建。现有界面集中在 `app/Sources/ContentView.swift`（单栏 `ScrollView`）与 `app/Sources/HotspotCalibrationView.swift`（基础弹窗），底层解析与系统替换能力已由 `CurParser`、`AniParser`、`CursorEngine`、`CursorLibrary` 与 `CursorController` 跑通。

动机与能力范围见 `proposal.md`，行为契约见 `specs/` 下三份规格。

## Goals / Non-Goals

**Goals:**
- 将主窗口重构为符合 macOS 人机界面规范的原生毛玻璃分栏工作台，兼顾 macOS 15 稳定运行与 macOS 26+ Liquid Glass 渐进增强。
- 在应用内实现基于真实 `NSCursor` 的 Live Cursor Playground，让用户在替换系统全局光标前即可安全试玩静态与动画指针并验证点击落点。
- 升级热点校准工作台，补齐棋盘格底纹、像素网格、键盘微调与恢复默认热点能力。
- 保持 `CurParser`、`AniParser`、`CursorEngine` 与 `library.json` 磁盘格式完全向后兼容。

**Non-Goals:**
- 不引入 WebView / Electron / Tauri 等 Web 运行时，不引入第三方 UI 框架依赖。
- 不在本变更中实现文件夹/`Install.inf`/`.zip` 导入、多角色 CGS 映射或菜单栏常驻 Helper。
- 不修改用户导入的原始 `.cur`/`.ani` 文件。

## Decisions

### 1. 窗口架构：原生 `NavigationSplitView` + 统一工具栏
- **选择**：采用 SwiftUI `NavigationSplitView`（左侧固定宽度范围的毛玻璃光标库边栏 + 右侧主舞台与底部/侧边检查器），配合 `.windowStyle(.hiddenTitleBar)` 与 `.windowToolbarStyle(.unified)`，默认窗口尺寸提升至约 `960 × 640`（最小 `780 × 540`）。
- **理由**：macOS 工具型桌面应用（如 Finder、Raycast、Preview）普遍采用“边栏列表 + 中央画布 + 检查器”结构，能把导入库、实时试玩舞台与元数据/操作清晰分层，避免单栏滚动导致的视觉拥挤。
- **备选方案**：保留单栏卡片流或改用 `TabView` 顶部标签页。单栏在库条目增多后操作按钮会被挤出首屏；顶部标签页会割裂“选皮肤 → 试玩 → 应用”的连续心流，故不采用。

### 2. Apple 原生毛玻璃与 Liquid Glass 双代适配层
- **选择**：封装轻量视图修饰符（如 `GlassSurfaceModifier` / `GlassControlModifier`），以 `#available(macOS 26.0, *)` 分支：
  - **macOS 26+**：使用原生 `.glassEffect(...)`、`GlassEffectContainer` 与 `.buttonStyle(.glass)` / `.glassProminent` 渲染悬浮控制条、背景切换胶囊与状态徽标。
  - **macOS 15**：使用 `.containerBackground(.ultraThinMaterial, for: .window)`、`.ultraThinMaterial` / `.thinMaterial` 配合 `1px` 半透明高光描边（`Color.primary.opacity(0.08)` / 暗色模式内高光）实现原生毛玻璃层次。
  - **无障碍回退**：监听 `@Environment(\.accessibilityReduceTransparency)`，开启“降低透明度”时自动切换为高对比度语义底色。
- **理由**：`app/project.yml` 部署目标为 macOS 15.0，而本机 Xcode 26.3 携带 `macosx26.2` SDK，条件编译可在同一份二进制中同时保证 macOS 15 兼容与 macOS 26 原生 Liquid Glass 体验，无需引入私有 AppKit 材质 API。
- **备选方案**：将最低系统版本直接升至 macOS 26.0。这会直接放弃当前开发机（macOS 15.8.1）与大量 macOS 15 用户，不可接受。

### 3. Live Cursor Playground：AppKit `NSView` + `NSTrackingArea` + 真实 `NSCursor`
- **选择**：通过 `NSViewRepresentable` 封装一个专用舞台宿主视图（`CursorPlaygroundHostView`），利用 `NSTrackingArea`（`.cursorUpdate` + `.mouseEnteredAndExited` + `.activeInKeyWindow`）接管舞台区域内的光标：
  - **静态 `.cur`**：构造 `NSCursor(image:hotSpot:)`，在 `cursorUpdate(with:)` 中调用 `.set()`。
  - **动画 `.ani`**：在指针进入舞台时启动按 `AniFile` 帧延迟驱动的 `Timer`（或 `DispatchSourceTimer`），逐帧切换预构建的 `[NSCursor]` 数组并调用 `currentCursor.set()`；指针离开舞台或窗口失焦时立即停止计时器并恢复 `NSCursor.arrow`。
  - **点击靶心**：在舞台内叠加 SwiftUI 模拟控件（按钮、输入框、靶心），靶心通过坐标转换计算真实点击点与靶心中心的像素偏差并触发涟漪动画。
- **理由**：相比隐藏系统光标后用 SwiftUI `Image` 跟随鼠标坐标绘制“假光标”，真实 `NSCursor` 零渲染延迟、受系统硬件指针合成器驱动，且能**真实检验热点坐标的点击落点**（假光标无法验证热点偏移）。
- **备选方案**：`NSCursor.hide()` + SwiftUI 叠加层跟随。存在 1–2 帧拖影延迟，且无法真实测试热点点击精度，仅适合作为辅助放大镜，不作为主试玩机制。

### 4. 热点校准工作台升级与保存联动
- **选择**：保留 `HotspotCalibrationView` 的 sheet/popover 入口与 `CursorLibrary.updateHotspot` 持久化契约，新增：
  - 棋盘格透明底纹（`Canvas` 绘制）与可选像素网格；
  - `.focusable()` + `.onKeyPress`（macOS 14+ 原生 SwiftUI API）支持方向键 1px / Shift+方向键 10px 微调；
  - “恢复文件默认”按钮（读取 `item.asset.defaultHotspot`）；
  - 保存热点后，若 `controller.isCurrentItemApplied` 为 `true`，自动调用 `controller.apply()` 以新热点刷新系统箭头，确保所见即所得。
- **理由**：对齐 `docs/stories/hotspot-calibration.md` 的核心交互要求，同时不改动 `library.json` schema。

### 5. 库缩略图缓存与安全删除
- **选择**：在 `CursorLibrary` 中增加 `remove(id:)` 方法（删除 `<UUID>.cur`/`.ani` 副本并原子写回 `library.json`）；在 `CursorController` 中增加 `removeEntry(_:)`，若待删除条目正是 `appliedItemID`，先执行 `restoreIfNeeded()` 再删除。边栏缩略图在内存字典中按 `entry.id` 懒加载缓存首帧 `NSImage`，避免滚动列表时重复解析文件。
- **理由**：当前 `CursorLibrary` 只增不删，桌面端用户无法清理误导入或测试条目；内存缓存首帧缩略图实现简单且不污染磁盘格式。

## Risks / Trade-offs

- **[动画 `NSCursor.set()` 在高频帧率下的闪烁或系统覆盖]** → 仅在鼠标位于舞台内且窗口处于激活状态时运行帧计时器；预构建每帧 `NSCursor` 对象避免计时器回调内重复分配图像；若系统控件（如 `NSTextField`）抢占光标，在舞台内使用自定义模拟文本区而非原生 `NSTextField` 以保持试玩光标稳定。
- **[macOS 26 Liquid Glass API 在 Xcode 26.2 SDK 中的签名差异]** → 实现阶段先用 `xcodebuild` 实机编译验证 `#available(macOS 26.0, *)` 分支，若某些修饰符在 macOS 26.2 SDK 中名称微调，仅调整封装层 `GlassSurfaceModifier`，不扩散到业务视图。
- **[边栏条目增多时的解析耗时]** → 缩略图按需异步/懒加载并缓存于内存；MVP 阶段单用户库规模较小，暂不引入磁盘缩略图缓存文件（`ponytail:` 若未来库超过数百条再考虑磁盘缓存）。
- **[保存校准后自动重应用系统光标的失败处理]** → 若自动重应用失败，保留已保存的热点数据并在界面展示明确错误提示，不回滚用户的校准结果。
