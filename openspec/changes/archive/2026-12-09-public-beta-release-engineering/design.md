## Context

当前 `AuraCursor` 已经具备 `scripts/release.sh`（支持 `--unsigned` 本地验证与 Developer ID + `notarytool` 公证模式），但缺少：
1. CI 持续集成定义（`.github/workflows/ci.yml`）；
2. 与 `docs/release-checklist.md` 对应的自动化本地预检入口；
3. Homebrew Cask 分发模板及产物 SHA-256 对接提示；
4. 与 29 项已归档 OpenSpec 规范一致的 `README.md` 与 `docs/release-checklist.md`。

同时本项目严格遵循**完全本地离线、零第三方依赖、零 TCC 隐私权限弹窗**红线，所有本地发布/预检脚本运行时不得发起任何外部网络请求。

## Goals / Non-Goals

- **Goals**
  - 为仓库建立可复用的 macOS CI 流水线（`push` / `pull_request` / `workflow_dispatch`）。
  - 提供单条命令 `./scripts/preflight-release.sh`（支持 `--quick` 与默认完整模式）在本地离线完成发布前核心自动化门禁检查，输出清晰的分步 PASS/FAIL 证据。
  - 在 `scripts/preflight-release.sh` 中将零网络请求 API 与零 TCC 权限声明固化为统一的三类静态检查项。
  - 提供符合 Homebrew Cask 规范的 `packaging/homebrew/auracursor.rb` 模板，并在 `scripts/release.sh` 输出可直接复制的 `version` / `sha256` 更新片段。
  - 更新 `README.md` 与 `docs/release-checklist.md`，彻底消除与代码现状的漂移。
- **Non-Goals**
  - 不修改 `app/Sources/` 或 `spike/Sources/` 中的 Swift 业务代码。
  - 不自动执行 `git push` 或触发真实 GitHub Release / Apple 公证上传。

## Decisions

1. **CI Runner、去重与并发控制（`.github/workflows/ci.yml`）**：
   - 使用 `macos-15` runner，配置 `concurrency`（按分支/PR 取消旧任务）及 `HOMEBREW_NO_AUTO_UPDATE: "1"` 加速 `brew install xcodegen`。
   - 依次执行 `cd spike && swift test --disable-sandbox`、`cd app && xcodegen generate`、Debug `xcodebuild` 与 `./scripts/release.sh --unsigned --skip-tests`（通过新增 `--skip-tests` 避免重复跑单测），最后校验 Hardened Runtime 与 `shasum -a 256 -c`。
2. **Hardened Runtime 精确核验命令**：
   - `codesign -dvv "$APP_OUT"` 的签名详情输出至 `stderr`，且 `--unsigned` 的 ad-hoc 签名输出组合标志 `flags=0x10002(adhoc,runtime)`。
   - 统一采用合并错误流并精确匹配 `CodeDirectory` 行的命令：
     ```bash
     codesign -dvv "$APP_OUT" 2>&1 | grep -Eq '^CodeDirectory .*flags=0x[0-9a-fA-F]+\([^)]*runtime[^)]*\)'
     ```
3. **两段式版本与 `Info.plist` 校验**：
   - 源码 `app/Info.plist` 使用 `$(MARKETING_VERSION)`、`$(CURRENT_PROJECT_VERSION)`、`$(MACOSX_DEPLOYMENT_TARGET)` 构建占位符，真值定义在 `app/project.yml`。
   - 第一段（`--quick` 与完整模式均执行）：校验 `app/Info.plist` 保持上述构建占位符，并从 `app/project.yml` 解析真实 `MARKETING_VERSION`、`CURRENT_PROJECT_VERSION` 与 `MACOSX_DEPLOYMENT_TARGET`。
   - 第二段（完整模式在 `release.sh --unsigned` 后执行）：使用 `/usr/libexec/PlistBuddy` 读取 `dist/AuraCursor.app/Contents/Info.plist` 的展开值，断言与 `app/project.yml` 完全一致且不含未展开的 `$(...)`。
4. **统一的三类静态红线黑名单（防漏报与防注释误报）**：
   - 扫描 `app/Sources`、`spike/Sources` 时先跳过纯单行注释行（`^[[:space:]]*//`），防止文档性注释触发误报；同时扫描 `app/Info.plist` 与 `app/project.yml`：
     - **网络 API**：`URLSession`、`NSURLConnection`、`NWConnection`、`CFNetwork`、`import Network`、`Network\.framework`
     - **TCC 监听/辅助功能 API**：`CGEvent\.tapCreate`、`CGEventTap`、`AXIsProcessTrusted`、`CGRequestListenEventAccess`、`NSEvent\.addGlobalMonitorForEvents`
     - **敏感权限声明键**：`NSAccessibilityUsageDescription`、`NSInputMonitoringUsageDescription`、`NSAppleEventsUsageDescription`、`NSScreenCaptureUsageDescription`、`INFOPLIST_KEY_NS(Accessibility|InputMonitoring|AppleEvents|ScreenCapture)UsageDescription`
5. **Homebrew Cask 模板（`packaging/homebrew/auracursor.rb`）与 `scripts/release.sh` 联动**：
   - 采用 Homebrew 标准逗号格式 `version "0.1,1"`（`version.csv.first` 为 `MARKETING_VERSION`，`version.csv.second` 为 `CURRENT_PROJECT_VERSION`），统一 GitHub Release Tag 约定为 `v#{version.csv.first}-b#{version.csv.second}`，对应 zip 文件名 `AuraCursor-#{version.csv.first}-b#{version.csv.second}-macos.zip`。
   - 包含 `depends_on macos: ">= :sequoia"`、`uninstall quit: "com.auracursor.app"`（确保升级/卸载前温和退出以恢复系统默认光标）以及 `zap trash` 清理列表（`~/Library/Application Support/AuraCursor`、`~/Library/Preferences/com.auracursor.app.plist`、`~/Library/Caches/com.auracursor.app`、`~/Library/Saved Application State/com.auracursor.app.savedState`）。
   - `scripts/release.sh` 新增可选参数 `--skip-tests`，并在末尾打印可直接复制粘贴的 `version "${VERSION},${BUILD}"` 与 `sha256 "${SHA256}"` 两行更新片段。

## Risks / Trade-offs

- **GitHub 仓库尚未绑定 remote**：`packaging/homebrew/auracursor.rb` 中的 `homepage` / `url` 使用明确的 `<OWNER>/AuraCursor` 占位符与注释，发布前替换为实际仓库所有者即可。
- **CI 无法在本地直接运行 GitHub Actions**：在本地将通过 Python `yaml` 解析校验 `.github/workflows/ci.yml`、`bash -n` 校验脚本、`ruby -c` 校验 Cask，并实跑 `./scripts/preflight-release.sh --quick` 与完整模式作为等效运行证据。
