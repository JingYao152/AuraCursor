# Tasks: 全 9 格式语料回归测试与菜单栏热键提示 / 录屏知情说明

## 1. 全 9 格式语料回归与安全边界测试（`AuraCursorCoreTests`）
- [x] 在 `spike/Tests/AuraCursorCoreTests/CorpusRegressionTests.swift` 保留既有 4 格式 20 样本与负向基线测试，并扩充覆盖全部 9 种输入格式的正向语料回归测试（`.cur`、`.ani`、含 GB18030 中文编码的 `Install.inf` 文件夹、含矢量包的 `.zip`、`.cape` 多角色多倍率无损往返、Linux Xcursor 静态/动画/主题目录包、PNG、单帧与多帧 GIF、SVG 1x/2x/3x 矢量）。
- [x] 在 `spike/Tests/AuraCursorCoreTests/CorpusRegressionTests.swift` 扩充跨格式负向安全边界语料套件（畸形、超限、路径穿越、符号链接逃逸/循环、重叠 TOC、损坏动画帧、Zip Bomb、不安全 SVG 等），严格断言源文件 SHA-256 100% 不变、临时目录零泄漏、错误与跳过原因均为可读中文。

## 2. 应用内知情说明与菜单栏方案直达热键提示（`App`）
- [x] 在 `app/Sources/FirstLaunchDisclosureView.swift` 复用 `AuraDesignTokens` 新增“录屏与多屏表现说明”条目（含 QuickTime / 系统截图录屏对 CGS 动态 sprite sheet 光标的原生限制、多屏 DPI 重采样表现及演练/录屏前一键恢复建议）并完善无障碍语义。
- [x] 在 `app/Sources/MenuBarView.swift` 的已保存方案切换列表中，对全局热键开启且已绑定直达 `hotkey` 的方案紧凑展示 `hotkey.displayString`（并在注册冲突时如实提示），保持原生 `MenuBarExtra(.menu)` 紧凑布局与静态红线零触发。

## 3. 验证、独立审查与归档
- [x] 在隔离 worktree 内依次执行 `swift test --disable-sandbox`、`xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build`、`./scripts/preflight-release.sh --quick --skip-tests`，并检查 `git diff --name-only` 确认仅修改授权边界内文件且 `project.pbxproj` 零改动。
- [x] 派发独立只读 Gemini Task Subagent 审查测试严密性、UI 布局/可访问性与文件边界，修复全部有效 P0/P1 问题并复验通过。
- [x] 同步 `openspec/specs/full-format-corpus-and-notices/spec.md`，归档变更至 `openspec/changes/archive/2026-12-13-expand-full-corpus-and-ui-notices/`，提交到 worktree 分支并在 `collab_board` 释放租约与汇报 `done`。
