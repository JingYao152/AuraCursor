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
   - 文档一致性检查：`README.md` 与 `docs/release-checklist.md` 不含过时的“核心三角色”或“v1.1 支持”表述，且包含 `preflight-release.sh`、`.github/workflows/ci.yml` 与 `packaging/homebrew/auracursor.rb` 指引。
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

### Requirement: Homebrew Cask 分发模板与 Release SHA-256 同步指引
仓库 MUST 提供 `packaging/homebrew/auracursor.rb` 模板，采用 `version "0.1,1"` 逗号格式与 `v#{version.csv.first}-b#{version.csv.second}` Tag 约定，指向 `AuraCursor-#{version.csv.first}-b#{version.csv.second}-macos.zip`，并声明 `depends_on macos: ">= :sequoia"`、`app "AuraCursor.app"`、`uninstall quit: "com.auracursor.app"` 以及完整的 `zap trash` 清理路径；`scripts/release.sh` MUST 支持可选 `--skip-tests` 参数，并在完成打包后直接输出可复制到 Cask 模板的 `version "${VERSION},${BUILD}"` 与 `sha256 "${SHA256}"` 片段。

#### Scenario: 执行 release.sh 后获得可直接用于更新 Cask 的校验信息
- **WHEN** 执行 `./scripts/release.sh --unsigned`（或带 `--skip-tests` / 正式签名模式）完成打包
- **THEN** 终端输出生成产物的路径、SHA-256 校验值以及可直接复制到 `packaging/homebrew/auracursor.rb` 的 `version` 与 `sha256` 更新片段

### Requirement: README 与发布检查清单对齐当前产品能力
`README.md` 与 `docs/release-checklist.md` MUST 准确反映 AuraCursor 当前已实现的 Public Beta 能力（13 角色系统替换与实时重绑定、多格式导入/导出、左手镜像、按应用规则、浅深外观联动、ANI 调速、CoreGraphics 非破坏性染色/柔光阴影、离线双主题入门包、零 TCC 全局热键、菜单栏上一套方案速切）以及新的 CI、preflight 脚本与 Homebrew Cask 流程。

#### Scenario: 审阅 README 与 release-checklist 均无过时表述且包含完整工程化入口
- **WHEN** 检索或审阅 `README.md` 与 `docs/release-checklist.md`
- **THEN** 两份文档均不再包含 `核心三角色` 或 `v1.1` 过时字样，且均包含 `scripts/preflight-release.sh`、`.github/workflows/ci.yml` 与 `packaging/homebrew/auracursor.rb` 的准确使用指引
