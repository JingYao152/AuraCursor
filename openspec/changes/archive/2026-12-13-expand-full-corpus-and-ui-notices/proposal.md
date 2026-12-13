# Proposal: 全 9 格式语料回归测试与菜单栏热键提示 / 录屏知情说明

## Background
当前 `CorpusRegressionTests.swift` 仅覆盖 `.cur`、`.ani`、`Install.inf` 文件夹与 `.zip` 四种输入形态（20 个有效样本），尚未把 Public Beta 之后陆续引入的 `.cape`、Linux Xcursor（单文件与主题目录）、PNG、多帧 GIF、SVG（1x/2x/3x 矢量及 ZIP 矢量包）以及 GB18030 中文编码 `Install.inf` 文件夹包纳入统一的全格式自动化语料回归与跨格式负向安全边界门禁。

同时，在应用内用户体验层面存在两处待补齐细节：
1. 首次启动与随时可回看的 `FirstLaunchDisclosureView` 尚未告知用户 macOS 系统录屏/截图（如 QuickTime）对 CGS 动态 sprite sheet 光标的原生渲染限制及多屏 DPI 重采样表现，以及演练/录屏前一键恢复系统默认光标的实用建议。
2. `per-scheme-hotkeys` 落地后，用户在 `GlobalHotkeysSheet` 可为已保存方案绑定直达快捷键，但在常驻菜单栏 `MenuBarView` 的“切换已保存方案”列表中尚无法直观看到各方案已绑定的直达热键提示。

## Goals
1. **全 9 格式正向语料与无损往返回归（`spike/Tests/AuraCursorCoreTests/CorpusRegressionTests.swift`）**：
   - 保留既有 4 格式 20 样本回归基线，并扩展覆盖全部 9 种输入格式：`.cur`、`.ani`、`Install.inf` 文件夹（含 GB18030 中文编码）、`.zip`（含矢量包）、`.cape`（多角色多倍率导出/导入无损往返）、Linux Xcursor（静态多尺寸、多帧动画与带 `index.theme` / 别名符号链接的完整主题目录）、PNG（小尺寸/高分辨率自动 1x+2x/非正方形/透明通道）、GIF（单帧与多帧变延迟动画）以及 SVG（1x/2x/3x 矢量渲染与声明热点）。
   - 严格断言每个样本解析或转换后原始源文件 SHA-256 100% 不变、ZIP 临时目录零泄漏。
2. **跨格式负向安全边界套件**：
   - 覆盖全部 9 种格式的畸形文件、尺寸/帧数/体积/嵌套/条目超限、路径穿越与外部/循环符号链接、重叠 TOC 区间、损坏动画帧与不安全 SVG（XXE/`<script>`/外链/`<foreignObject>`）负向语料。
   - 严格断言 100% 安全拒绝或跳过、不向目标目录外写文件、源文件 SHA-256 不变、临时目录零泄漏，且每一项错误或跳过原因均为可读中文提示。
3. **应用内知情说明与菜单栏方案直达热键提示（`FirstLaunchDisclosureView.swift` & `MenuBarView.swift`）**：
   - 在 `FirstLaunchDisclosureView.swift`（复用 `AuraDesignTokens`）新增“录屏与多屏表现说明”条目，并补充无障碍组合语义。
   - 在 `MenuBarView.swift` 的已保存方案切换列表中，当全局热键总开关开启且方案绑定了直达 `hotkey` 时，以原生紧凑格式展示 `hotkey.displayString`（并在注册被其他应用占用时如实标注冲突），不破坏菜单栏紧凑布局。

## Non-Goals
- 不修改 `app/project.yml`、`app/AuraCursor.xcodeproj/**`、`app/Assets.xcassets/**`、`README.md`、`docs/**`、`scripts/**`、`packaging/**`。
- 不在 `app/Sources/` 新增 Swift 文件，确保 `project.pbxproj` 零 diff。
- 不在测试或构建期间修改宿主系统的桌面光标（不运行 `aura-spike apply`）。
- 不引入任何网络调用或受限系统权限 API，严格通过 `scripts/preflight-release.sh` 静态扫描红线。
