## 1. AuraCursorCore 核心三角色边界扩展

- [x] 1.1 更新 `spike/Sources/AuraCursorCore/CursorRole.swift`：新增 `isCoreApplicable`（对 `.arrow`、`.ibeam`、`.hand` 返回 `true`）、核心角色目标操作文案（如“应用到系统箭头 / 文本光标 / 手型光标”）与核心角色枚举集合，保持现有编码与向后兼容
- [x] 1.2 补充/更新 `spike/Tests/AuraCursorCoreTests/InfFolderPackTests.swift` 中角色可应用性断言，覆盖箭头、文本、手型为可应用核心角色且其余 14 个角色为非核心角色

## 2. CursorEngine 多键探测、增量快照与按角色恢复

- [x] 2.1 更新 `spike/Sources/AuraSpike/CursorEngine.swift`：新增核心三角色 CGS 键名解析器（`Arrow`/`ArrowS`、`IBeam`/`IBeamS`、`com.apple.cursor.13`）与逐角色只读健康探测接口
- [x] 2.2 升级 `CursorEngine.snapshot(keys:to:)` 与 `restore(keys:from:)` 支持增量合并 `SnapshotManifest`（不覆盖已有键的原始系统快照）、按单键恢复并清理该键记录、以及多键统一回退清理

## 3. 多角色会话持久化与生命周期守卫

- [x] 3.1 向后兼容扩展 `app/Sources/CursorSessionStore.swift`：新增 `appliedEntriesByRole: [String: UUID]?`，兼容旧版 `lastAppliedEntryID` 平滑迁移
- [x] 3.2 升级 `app/Sources/CursorController.swift`：将 `appliedItemID` 升级为 `appliedEntryIDsByRole: [CursorRole: UUID]` 与逐角色能力/预期表，实现单角色应用/恢复、同包核心角色一键应用（遇越界未校准项弹窗让用户选择跳过或以中心热点应用），以及退出/重启/崩溃/唤醒/热插拔/移除条目/重置全路径的多角色一致守护

## 4. 工作台与菜单栏多角色交互呈现

- [x] 4.1 更新 `app/Sources/ContentView.swift`：适配文本与手型条目的应用/恢复按钮文案，在同包含 ≥2 个核心角色时显示“应用本包核心角色”入口与越界热点选择弹窗，更新非核心角色提示为“已保存，v1.1 支持应用”，并在边栏与顶部状态胶囊用紧凑徽标（如 `箭头 · 文本 · 手型`）展示多角色已应用状态
- [x] 4.2 更新 `app/Sources/MenuBarView.swift`：逐行列出当前已应用的核心角色条目，支持单角色恢复与“恢复全部系统光标”

## 5. 全量构建、单测与实机验证

- [x] 5.1 运行 `cd spike && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --disable-sandbox` 与 `cd app && xcodegen generate && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug -derivedDataPath build build`，确认全量单测与构建零报错
- [x] 5.2 实机验证核心三角色应用与恢复场景：单角色应用（箭头/文本/手型）、同包核心角色一键应用、增量多键原始快照保护、单角色恢复与全部恢复、退出/崩溃恢复及旧版 `session.json` 迁移兼容
