## 1. CI 与离线发布前预检
- [x] 1.1 新增 `.github/workflows/ci.yml`，配置 `concurrency`、`HOMEBREW_NO_AUTO_UPDATE=1` 与 `macos-15` runner，依次执行 `swift test --disable-sandbox`、`xcodegen generate`、Debug 构建、`./scripts/release.sh --unsigned --skip-tests`、精确 Hardened Runtime 核验与 `.zip.sha256` 校验。
- [x] 1.2 新增可执行脚本 `scripts/preflight-release.sh`（支持默认完整模式与 `--quick` 模式），覆盖单元测试、三类统一静态红线扫描（跳过纯 `//` 注释行并包含 `app/project.yml`）、两段式版本与 `Info.plist` 校验、Cask 语法与一致性校验、文档过时词核查，以及完整模式下的 Debug 构建与 `--unsigned` Release 签名/SHA-256 核验。

## 2. Homebrew Cask 模板与发布脚本增强
- [x] 2.1 新增 `packaging/homebrew/auracursor.rb` 标准 Cask 模板（`version "0.1,1"`、`v#{version.csv.first}-b#{version.csv.second}` Tag 约定、`depends_on macos: ">= :sequoia"`、`uninstall quit: "com.auracursor.app"` 与完整 `zap trash` 清单）。
- [x] 2.2 更新 `scripts/release.sh`，增加 `--skip-tests` 可选参数并在生成 `.zip.sha256` 后输出可直接复制的 `version "${VERSION},${BUILD}"` 与 `sha256 "${SHA256}"` Cask 更新片段（保持 `--unsigned` 与正式公证模式兼容）。

## 3. 文档全面对齐
- [x] 3.1 更新 `README.md`，移除过时的“核心三角色 / v1.1”表述，完整同步已实现的 13 角色替换与重绑定、多格式支持、视觉工坊、按应用规则、双外观联动、离线双主题入门包、零 TCC 全局热键、菜单栏速切，以及 CI、preflight 脚本与 Homebrew Cask 说明。
- [x] 3.2 更新 `docs/release-checklist.md`，接入 `./scripts/preflight-release.sh`、GitHub Actions CI 门禁与 Homebrew Cask 模板核对项，并同步将第 2/4 节中的“核心三角色”实机核验更新为 13 角色重绑定与当前 Public Beta 能力范围。

## 4. 验证与归档
- [x] 4.1 校验 `.github/workflows/ci.yml` YAML 语法、`scripts/*.sh` 的 `bash -n` 语法以及 `ruby -c packaging/homebrew/auracursor.rb` 语法。
- [x] 4.2 在 worktree 内运行 `cd spike && swift test --disable-sandbox`、`cd app && xcodegen generate && xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build`、`./scripts/preflight-release.sh --quick` 以及完整模式 `./scripts/preflight-release.sh`，并检查 `git diff --stat` 确认未改动任何 Swift 业务代码且未引入意外的 `xcodeproj` 脏 diff 或未追踪构建产物。
- [x] 4.3 合并前归档 OpenSpec 变更至 `openspec/changes/archive/2026-12-09-public-beta-release-engineering/` 并同步 spec 至 `openspec/specs/public-beta-release-engineering/spec.md`。
