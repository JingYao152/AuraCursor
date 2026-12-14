## Purpose

建立 AuraCursor Public Beta 的工程化发布基础设施，包括自动化 macOS CI 门禁、离线可运行的发布前 preflight 校验脚本、标准化 Homebrew Cask 模板以及与当前代码能力完全对齐的文档。

## Requirements

### Requirement: 自动化 macOS CI 验证门禁
仓库 MUST 包含 `.github/workflows/ci.yml`，支持 `push`（`main`）、`pull_request`（`main`）与 `workflow_dispatch` 触发，配置并发取消，并在 `macos-15` 环境自动执行核心单元测试（`cd spike && swift test --disable-sandbox`）、Xcode 工程生成（`cd app && xcodegen generate`）、Debug 构建与 `./scripts/release.sh --unsigned --skip-tests` 打包；打包后 MUST 通过 `codesign --verify --deep --strict`、精确匹配 `CodeDirectory` 中的 `runtime` 标志（`codesign -dvv "$APP_OUT" 2>&1 | grep -Eq '^CodeDirectory .*flags=0x[0-9a-fA-F]+\([^)]*runtime[^)]*\)'`）以及 `.zip.sha256` 校验。

#### Scenario: 推送、PR 或手动触发 CI 时完整执行构建与签名检查
- **WHEN** 向 `main` 推送提交、发起针对 `main` 的 Pull Request 或手动触发 `workflow_dispatch`
- **THEN** CI 工作流依次执行单元测试、XcodeGen、Debug 构建、`--unsigned` Release 归档、Hardened Runtime 精确核验与 SHA-256 校验；任一环节失败时工作流作业 MUST 以非零状态失败并标记该次检查未通过

### Requirement: 离线发布前 Preflight 校验脚本
仓库 MUST 提供离线零依赖脚本 `scripts/preflight-release.sh`（默认完整模式与 `--quick`）：共有检查 MUST 覆盖单测、零网络/零 TCC 红线、`app/AuraCursor.entitlements` 零键白名单、版本与 Homebrew 7 Cask（`depends_on macos: :sequoia` 与 `livecheck`）、全部 `.github/workflows/*.yml` 语法、`release.sh --check-config --self-test`、双语文档一致性及 `openspec/specs/` 零待填；完整模式 MUST 额外校验 Debug、Hardened Runtime 归档、6 张 `.lproj/*.strings` 与 `.sha256`。

#### Scenario: 开发者在本地离线运行完整模式或快速模式 preflight 脚本
- **WHEN** 开发者在工作区根目录执行 `./scripts/preflight-release.sh` 或 `./scripts/preflight-release.sh --quick`
- **THEN** 脚本按模式逐项输出检查结果并在全部通过时以退出码 `0` 结束

#### Scenario: 存在红线违规或校验失败时脚本明确报错退出
- **WHEN** 源码、非空 Entitlements、工作流 YAML、配置或文档违反静态红线、版本一致性或构建门禁
- **THEN** 脚本 MUST 以非零退出码终止并输出具体失败项与定位信息

#### Scenario: 英文 README 缺失、含过时表述、缺少必需工程路径或双向互链断裂时门禁失败
- **WHEN** `README.en.md` 不存在或不可读、包含过时词（如 `核心三角色`、`core three roles`、`v1.1`、`--no-quarantine`）、缺少四处必需工程路径引用之一，或 `README.md` 与 `README.en.md` 任意一侧顶部前 20 行缺少精确整行双向语言切换条
- **THEN** `scripts/preflight-release.sh` Step 5 MUST 以非零退出码终止并输出具体失败原因

### Requirement: Homebrew Cask 分发模板与 Release SHA-256 同步指引
仓库 MUST 提供与公开 Tap 字节级一致的 `packaging/homebrew/auracursor.rb` 模板，采用 `version "0.2,2"` 逗号格式、`v#{version.csv.first}-b#{version.csv.second}` Tag 约定、`:github_releases` `livecheck`、`depends_on macos: :sequoia`、`app "AuraCursor.app"`、`uninstall quit: "com.auracursor.app"`、`zap trash` 与未公证 Beta `caveats`；`scripts/release.sh` MUST 支持 `--skip-tests` 与双模公证并输出 Cask 更新片段与 `dist/release-metadata.json`。

#### Scenario: 执行 release.sh 后获得可直接用于更新 Cask 的校验信息
- **WHEN** 执行 `./scripts/release.sh --unsigned`（或带 `--skip-tests` / 正式签名公证模式）完成打包
- **THEN** 终端输出生成产物的路径、SHA-256 校验值以及可直接复制到 `packaging/homebrew/auracursor.rb` 的 `version` 与 `sha256` 更新片段，并写入 `dist/release-metadata.json`

### Requirement: README 与发布检查清单对齐当前产品能力
`README.md`、`README.en.md` 与 `docs/release-checklist.md` MUST 准确反映 `v0.2-b2` 全部产品能力，包含顶部双向语言切换入口、`v0.2-b2` 下载与真实 Homebrew Tap 安装命令（`brew tap JingYao152/tap`、`brew trust --tap JingYao152/tap`、`brew install --cask JingYao152/tap/auracursor`，严禁出现已移除的 `--no-quarantine`）、`xattr -cr` 指引、离线优先手动版本检查入口、录屏限制规避建议，以及 `docs/signing-and-notarization.md`、CI、preflight 与 Cask 入口。

#### Scenario: 审阅 README 与 release-checklist 均无过时表述且包含完整工程化入口
- **WHEN** 检索或审阅 `README.md`、`README.en.md` 与 `docs/release-checklist.md`
- **THEN** 三份文档均不再包含 `核心三角色`、`v1.1` 或 `--no-quarantine` 过时字样，且均包含 `scripts/preflight-release.sh`、`.github/workflows/ci.yml`、`packaging/homebrew/auracursor.rb` 与 `docs/signing-and-notarization.md` 的准确使用指引

#### Scenario: 审阅 post-v0.1-b1 高阶能力与录屏兼容性说明
- **WHEN** 审阅 `README.md`、`README.en.md` 与 `docs/release-checklist.md` 的功能及安全/常见问题章节
- **THEN** 文档均准确覆盖方案级直达热键（双向冲突保护）、6 套离线风格预设与原子批量调色/单步撤销、按应用规则绑定已保存方案与本地零权限应用搜索，以及 QuickTime 等录屏/截图下自定义 CGS 光标与多帧动画光标的表现说明及规避建议

#### Scenario: 审阅英文首页与双向语言切换入口
- **WHEN** 海外 macOS 用户或开源开发者打开 `README.md` 或 `README.en.md`
- **THEN** 可在顶部徽章下方直接通过双向语言切换入口在中英文首页间一键跳转，且 `README.en.md` 完整覆盖全部 9 种输入格式、离线入门包、13 角色、热键/配色/按应用规则/双语实时切换、`v0.2-b2` 下载与 Homebrew Tap 安装命令、`xattr -cr`、安全底线、录屏已知限制及本地构建与公证打包命令

#### Scenario: 审阅 Homebrew Tap 安装命令与正式公证切换提示
- **WHEN** 审阅 `README.md`、`README.en.md` 与 `docs/release-checklist.md` 的安装及发版章节
- **THEN** 双语 README 提供完整的 `JingYao152/tap` 安装命令，且 `docs/release-checklist.md` 明确提示首次启用正式公证发版前同步移除 Cask 未公证 `caveats`

### Requirement: 发版说明与端到端回归剧本同步
仓库 MUST 维护面向用户的对应版本发行说明（如 `docs/release-notes-v0.1-b2.md`、`docs/release-notes-v0.2-b1.md`、`docs/release-notes-v0.2-b2.md`）与端到端自动化验收剧本 `docs/e2e-computer-use-playbook.md`：当前版本发行说明 `docs/release-notes-v0.2-b2.md` MUST 以中英双语完整汇总新增能力、已知录屏/截图限制、升级指引（含 `xattr -cr` 与 Homebrew Cask 指引）及准确的 SHA-256 校验值；`docs/e2e-computer-use-playbook.md` MUST 包含方案级直达热键、离线风格预设与批量调色/撤销、按应用规则绑定方案与本地应用搜索的端到端回归用例。

#### Scenario: 发版前查阅 Release Notes 与端到端验收剧本可直接执行验收与核验校验和
- **WHEN** 维护者在发版筹备阶段查阅当前版本 `docs/release-notes-v0.2-b2.md` 与 `docs/e2e-computer-use-playbook.md`
- **THEN** 能够按剧本逐条执行核心及新增高阶能力的 UI 与 CLI/JSON 双重断言回归，并在打包产出 `.zip.sha256` 后在当前版本 Release Notes 中完成双语发布说明与 SHA-256 校验值定稿

### Requirement: OpenSpec 主规格元数据无待定占位符残留
仓库 `openspec/specs/` 下所有已归档主规格的 `## Purpose` 与正文 MUST 具备准确完整的语义描述，不得残留归档工具自动生成的待定占位文本（`created by archiving change ... Update Purpose after archive`）。

#### Scenario: 全仓扫描 openspec/specs 不存在待定占位文本
- **WHEN** 检索 `openspec/specs/` 目录中的待定占位文本与归档默认提示
- **THEN** 命中数为 `0`，包括 `openspec/specs/track-ab-review-hardening/spec.md` 在内的全部主规格均具备清晰的 `## Purpose` 描述

### Requirement: 离线优先的手动 GitHub Releases 版本检查入口
应用 MUST 在严格维持默认零网络请求（应用二进制内严禁引入 `URLSession`、`NSURLConnection`、`NWConnection`、`CFNetwork` 或 `Network.framework`）的前提下，于 macOS 应用菜单栏（`AuraCursor` 主菜单）、主窗口工具栏「生命周期与安全」菜单及菜单栏常驻弹窗中提供中英双语的「检查更新（当前 v<VERSION>-b<BUILD>）…」入口；仅当用户主动点击该入口时，通过 `NSWorkspace.shared.open` 调用系统默认浏览器打开官方 GitHub Releases 页面（`https://github.com/JingYao152/AuraCursor/releases`）。

#### Scenario: 用户查看当前版本并主动点击检查更新且应用自身保持零网络请求
- **WHEN** 应用启动、后台常驻或用户在菜单中浏览该入口并主动点击「检查更新（当前 v0.2-b2）… / Check for Updates (Current v0.2-b2)…」
- **THEN** 启动与常驻期间不发起任何后台网络请求且通过 `scripts/preflight-release.sh` 零网络 API 静态扫描，菜单项实时随语言切换显示当前版本标识，点击后由系统默认浏览器打开官方 GitHub Releases 页面
