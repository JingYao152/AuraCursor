## Purpose

建立 AuraCursor Public Beta 的工程化发布基础设施，包括自动化 macOS CI 门禁、离线可运行的发布前 preflight 校验脚本、标准化 Homebrew Cask 模板以及与当前代码能力完全对齐的文档。

## Requirements

### Requirement: 自动化 macOS CI 验证门禁
仓库 MUST 包含 `.github/workflows/ci.yml`，支持 `push`（`main`）、`pull_request`（`main`）与 `workflow_dispatch` 触发，配置并发取消，并在 `macos-15` 环境自动执行核心单元测试（`cd spike && swift test --disable-sandbox`）、Xcode 工程生成（`cd app && xcodegen generate`）、Debug 构建与 `./scripts/release.sh --unsigned --skip-tests` 打包；打包后 MUST 通过 `codesign --verify --deep --strict`、精确匹配 `CodeDirectory` 中的 `runtime` 标志（`codesign -dvv "$APP_OUT" 2>&1 | grep -Eq '^CodeDirectory .*flags=0x[0-9a-fA-F]+\([^)]*runtime[^)]*\)'`）以及 `.zip.sha256` 校验。

#### Scenario: 推送、PR 或手动触发 CI 时完整执行构建与签名检查
- **WHEN** 向 `main` 推送提交、发起针对 `main` 的 Pull Request 或手动触发 `workflow_dispatch`
- **THEN** CI 工作流依次执行单元测试、XcodeGen、Debug 构建、`--unsigned` Release 归档、Hardened Runtime 精确核验与 SHA-256 校验；任一环节失败时工作流作业 MUST 以非零状态失败并标记该次检查未通过

### Requirement: 离线发布前 Preflight 校验脚本
仓库 MUST 提供可执行脚本 `scripts/preflight-release.sh`，在完全离线且零额外依赖的条件下支持默认完整模式与 `--quick` 快速模式：
1. **快速与完整模式共有检查**：
   - `cd spike && swift test --disable-sandbox` 全部通过；
   - 三类静态红线扫描（网络 API、TCC API、Info.plist/`app/project.yml` 权限键），扫描 Swift 源码时跳过纯单行 `//` 注释行；
   - 第一段版本校验：`app/Info.plist` 保留 `$(MARKETING_VERSION)` / `$(CURRENT_PROJECT_VERSION)` / `$(MACOSX_DEPLOYMENT_TARGET)`，且可从 `app/project.yml` 解析有效版本号与最低系统版本；
   - `packaging/homebrew/auracursor.rb` 存在、通过 `ruby -c` 语法校验，且版本与最低系统版本配置与 `app/project.yml` 一致；
   - 文档一致性检查：`README.md`、`README.en.md` 与 `docs/release-checklist.md` 均存在且可读，不含过时的中英文三角色表述（“核心三角色”、`core three/3 roles`、`three core roles`）或带边界的 `v1.1`/`V1.1`（不误报 `v1.10`/`v1.1.0`），均包含 `scripts/preflight-release.sh`、`.github/workflows/ci.yml` 与 `packaging/homebrew/auracursor.rb` 指引，且 `README.md` 与 `README.en.md` 顶部前 20 行内分别包含精确整行双向语言切换条（`**简体中文** | [English](README.en.md)` 与 `[简体中文](README.md) | **English**`）。
2. **完整模式额外检查**：
   - 执行 `cd app && xcodegen generate` 与 Debug `xcodebuild`；
   - 执行 `./scripts/release.sh --unsigned --skip-tests`；
   - 执行 `codesign --verify --deep --strict` 与 Hardened Runtime `CodeDirectory` `runtime` 标志精确核验；
   - 第二段版本校验：用 `/usr/libexec/PlistBuddy` 读取 `dist/AuraCursor.app/Contents/Info.plist` 展开值，断言与 `app/project.yml` 一致且不含 `$(...)`；
   - 执行 `shasum -a 256 -c` 校验生成的 `.zip.sha256`。

#### Scenario: 开发者在本地离线运行完整模式或快速模式 preflight 脚本
- **WHEN** 开发者在工作区根目录执行 `./scripts/preflight-release.sh` 或 `./scripts/preflight-release.sh --quick`
- **THEN** 脚本按模式逐项输出检查结果并在全部通过时以退出码 `0` 结束

#### Scenario: 存在红线违规或校验失败时脚本明确报错退出
- **WHEN** 源码、配置或文档违反静态红线、版本一致性或构建门禁
- **THEN** 脚本 MUST 以非零退出码终止并输出具体失败项与定位信息

#### Scenario: 英文 README 缺失、含过时表述、缺少必需工程路径或双向互链断裂时门禁失败
- **WHEN** `README.en.md` 不存在或不可读、包含过时词（如 `核心三角色`、`core three roles`、`v1.1`）、缺少三处必需工程路径引用之一，或 `README.md` 与 `README.en.md` 任意一侧顶部前 20 行缺少精确整行双向语言切换条
- **THEN** `scripts/preflight-release.sh` Step 5 MUST 以非零退出码终止并输出具体失败原因

### Requirement: Homebrew Cask 分发模板与 Release SHA-256 同步指引
仓库 MUST 提供 `packaging/homebrew/auracursor.rb` 模板，采用 `version "0.1,1"` 逗号格式与 `v#{version.csv.first}-b#{version.csv.second}` Tag 约定，指向 `AuraCursor-#{version.csv.first}-b#{version.csv.second}-macos.zip`，并声明 `depends_on macos: ">= :sequoia"`、`app "AuraCursor.app"`、`uninstall quit: "com.auracursor.app"` 以及完整的 `zap trash` 清理路径；`scripts/release.sh` MUST 支持可选 `--skip-tests` 参数，并在完成打包后直接输出可复制到 Cask 模板的 `version "${VERSION},${BUILD}"` 与 `sha256 "${SHA256}"` 片段。

#### Scenario: 执行 release.sh 后获得可直接用于更新 Cask 的校验信息
- **WHEN** 执行 `./scripts/release.sh --unsigned`（或带 `--skip-tests` / 正式签名模式）完成打包
- **THEN** 终端输出生成产物的路径、SHA-256 校验值以及可直接复制到 `packaging/homebrew/auracursor.rb` 的 `version` 与 `sha256` 更新片段

### Requirement: README 与发布检查清单对齐当前产品能力
`README.md`、`README.en.md` 与 `docs/release-checklist.md` MUST 共同准确反映 AuraCursor 当前已实现的 Public Beta（`v0.1-b2`）能力（13 角色系统替换与实时重绑定、9 种输入格式导入与 `.cape` 导出、左手镜像、动画光标调速、CoreGraphics 非破坏性染色/柔光阴影、6 套离线视觉风格预设与整包/已应用角色原子批量调色及单步撤销、离线双主题入门包、按应用规则与已保存方案绑定及零权限本地应用搜索、浅深外观联动、零 TCC 自定义全局热键与方案级直达热键及双向冲突保护、菜单栏上一套方案速切），包含 QuickTime 等系统录屏/截图兼容性说明或核验项，以及完整的 CI（`.github/workflows/ci.yml`）、preflight 脚本（`scripts/preflight-release.sh`）与 Homebrew Cask（`packaging/homebrew/auracursor.rb`）入口；其中面向终端用户与开源开发者的双语首页 `README.md` 与 `README.en.md` MUST 在顶部徽章下方分别提供 `**简体中文** | [English](README.en.md)` 与 `[简体中文](README.md) | **English**` 双向语言切换入口，并完整覆盖 9 种输入格式细节（含 `.cur`/`.ani`/`Install.inf`/`.zip`/`.cape`/Xcursor/PNG/GIF/SVG 1x–3x 矢量渲染）、Live Cursor Playground 与像素级热点校准、动画 `0.5×–2.0×` 调速、`v0.1-b2` 下载与未公证包 `xattr -cr` 解隔离指引、安全底线、多帧动画光标（CoreGraphics 垂直 sprite strip）在截图/录屏与远程桌面下的已知限制及基于现有功能的规避建议、以及完整的本地构建与公证打包命令。

#### Scenario: 审阅 README 与 release-checklist 均无过时表述且包含完整工程化入口
- **WHEN** 检索或审阅 `README.md`、`README.en.md` 与 `docs/release-checklist.md`
- **THEN** 三份文档均不再包含 `核心三角色` 或 `v1.1` 过时字样，且均包含 `scripts/preflight-release.sh`、`.github/workflows/ci.yml` 与 `packaging/homebrew/auracursor.rb` 的准确使用指引

#### Scenario: 审阅 post-v0.1-b1 高阶能力与录屏兼容性说明
- **WHEN** 审阅 `README.md`、`README.en.md` 与 `docs/release-checklist.md` 的功能及安全/常见问题章节
- **THEN** 文档均准确覆盖方案级直达热键（双向冲突保护）、6 套离线风格预设与原子批量调色/单步撤销、按应用规则绑定已保存方案与本地零权限应用搜索，以及 QuickTime 等录屏/截图下自定义 CGS 光标与多帧动画光标的表现说明及规避建议

#### Scenario: 审阅英文首页与双向语言切换入口
- **WHEN** 海外 macOS 用户或开源开发者打开 `README.md` 或 `README.en.md`
- **THEN** 可在顶部徽章下方直接通过双向语言切换入口在中英文首页间一键跳转，且 `README.en.md` 完整覆盖全部 9 种输入格式、离线入门包、13 角色、热键/配色/按应用规则、`v0.1-b2` 下载与 `xattr -cr`、安全底线、录屏已知限制及本地构建与公证打包命令

### Requirement: 发版说明与端到端回归剧本同步
仓库 MUST 维护面向用户的 `docs/release-notes-v0.1-b2.md` 与端到端自动化验收剧本 `docs/e2e-computer-use-playbook.md`：`docs/release-notes-v0.1-b2.md` MUST 完整汇总自 `v0.1-b1` 以来的新增能力、稳定性加固、已知录屏/截图限制、升级指引（含未公证包 `xattr -cr` 与 Homebrew Cask 指引）及清晰的 SHA-256 待回填位置提示；`docs/e2e-computer-use-playbook.md` MUST 包含方案级直达热键、离线风格预设与批量调色/撤销、按应用规则绑定方案与本地应用搜索的端到端回归用例与双重断言。

#### Scenario: 发版前查阅 Release Notes 与端到端验收剧本可直接执行验收与回填校验和
- **WHEN** 维护者在发版筹备阶段查阅 `docs/release-notes-v0.1-b2.md` 与 `docs/e2e-computer-use-playbook.md`
- **THEN** 能够按剧本逐条执行核心及新增高阶能力的 UI 与 CLI/JSON 双重断言回归，并在打包产出 `.zip.sha256` 后直接定位 `docs/release-notes-v0.1-b2.md` 中的 SHA-256 待回填区完成发布说明定稿

### Requirement: OpenSpec 主规格元数据无待定占位符残留
仓库 `openspec/specs/` 下所有已归档主规格的 `## Purpose` 与正文 MUST 具备准确完整的语义描述，不得残留归档工具自动生成的待定占位文本（`created by archiving change ... Update Purpose after archive`）。

#### Scenario: 全仓扫描 openspec/specs 不存在待定占位文本
- **WHEN** 检索 `openspec/specs/` 目录中的待定占位文本与归档默认提示
- **THEN** 命中数为 `0`，包括 `openspec/specs/track-ab-review-hardening/spec.md` 在内的全部主规格均具备清晰的 `## Purpose` 描述
