# Tasks: 主窗口工作台、菜单栏本地化与双端语言切换器

## 1. OpenSpec 规范与隔离准备
- [x] 基于 `main`（`8389193`）创建独立 worktree `/Volumes/数据/10-projects/AuraCursor-worktrees/i18n-shell-ui`（分支 `gemini/feat/i18n-shell-and-menubar`），并在 `collab_board`（`project:AuraCursor`）锁定全部 9 条独占路径租约并记录 `lease_id`。
- [x] 编写 `openspec/changes/localize-shell-and-menubar/`（`proposal.md`、`design.md`、`tasks.md`、`specs/i18n-shell-and-menubar/spec.md`）并通过 `openspec validate localize-shell-and-menubar --strict` 校验。

## 2. Shell String Catalog 词条补充
- [x] 在完整保留 `shell.banner.dismiss` 与 `shell.menubar.accessibility_label` 两条种子词条的基础上，扩充 `app/Resources/Shell.xcstrings`，为 6 个主工作台与菜单栏视图的全部用户可见文案、`.help`、告警弹窗、无障碍标签及语言切换子菜单提供完整 `zh-Hans` / `en` `translated` 词条，遵循非计数像素尺寸使用 `%@` 与英语单复数精确分键约定。

## 3. 6 个核心视图本地化、双端语言切换器与排版优化
- [x] 本地化 `app/Sources/ContentView.swift`（工具栏、状态胶囊、方案菜单、生命周期与安全菜单、语言切换子菜单、空态工作区、拖拽浮层、告警与确认对话框），确保工具栏状态胶囊在英文界面下紧凑不截断。
- [x] 本地化 `app/Sources/MenuBarView.swift`（状态区、按角色恢复、主操作与开关、方案列表与热键冲突提示），并接入遍历 `AuraLanguage.allCases` 的语言切换子菜单。
- [x] 本地化 `app/Sources/CursorInspectorBar.swift`（元数据行、SVG 逻辑尺寸行、ANI 倍速行、外观着色/风格预设/批量应用行、响应式操作按钮与动画提示），确保英文界面下检查器行与按钮组紧凑不截断，非计数尺寸/坐标使用 `%@`。
- [x] 本地化 `app/Sources/LibrarySidebarView.swift`（搜索栏、筛选器、分组头按钮提示与无障碍标签、右键菜单、条目元信息、空库/空搜索提示、底部统计与导入入口）。
- [x] 本地化 `app/Sources/CursorPlaygroundView.swift`：将 `PlaygroundBackdrop` 改为稳定英文 `rawValue`（`light` / `dark` / `checkerboard`）并提供本地化 `displayName`；为 `CursorPlaygroundView` 与 `TargetBullseyeView` 补充 `@Environment(\.locale) private var locale` 重绘依赖；消除分段控件硬编码宽度裁切。
- [x] 本地化 `app/Sources/FeedbackBannersStack.swift`（导入进度、崩溃恢复/辅助功能/健康检查/登录项操作按钮、重复导入提示、多文件处理摘要与关闭提示）。

## 4. 构建验证、独立审查与归档收尾
- [x] 设置 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`，运行 `cd app && xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build` 与 `cd .. && ./scripts/preflight-release.sh --quick`，校验 `Shell.xcstrings` JSON / String Catalog 合法性及编译产物 `{zh-Hans,en}.lproj/Shell.strings`，并用 `git diff --name-only` 确认严格遵守独占白名单且 `project.pbxproj` 零改动。
- [x] 派发独立只读 Gemini Task Subagent 审查 P0/P1/P2 问题，修复全部有效 P0/P1（及有价值 P2）后复测全绿。
- [x] 执行 `openspec archive localize-shell-and-menubar --yes` 归档规范并同步生成 `openspec/specs/i18n-shell-and-menubar/spec.md`，提交至 worktree 分支（不修改主仓库、不 merge 回 `main`），按各自 `lease_id` 精确释放租约并在 `collab_board` 回报 `done`。
