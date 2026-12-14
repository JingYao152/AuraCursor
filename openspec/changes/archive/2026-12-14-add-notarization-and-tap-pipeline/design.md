# Design: add-notarization-and-tap-pipeline

## Context

AuraCursor 当前基线为 `v0.2-b1`（`acaf0dc`），本地开发环境钥匙串暂无 Apple Developer ID 证书（`0 valid identities`）。为确保当前可离线完整验证、且未来填入 Apple 证书与 App Store Connect API Key Secrets 后无需改代码即可一键升级为正式公证发版并自动同步 `JingYao152/homebrew-tap`，需设计双模（Developer ID 公证 / `--unsigned` Hardened Runtime 降级）发布架构。

## Goals / Non-Goals

### Goals
- 通过空字典 `<dict/>` 的 `app/AuraCursor.entitlements` 与 Release 级 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS: NO`，确保公证产物零特权且绝不混入 `get-task-allow`。
- 在 `scripts/release.sh` 中实现确定性的三路公证凭据路由（API Key > Keychain Profile > Apple ID）、离线 `--check-config --self-test` 全分支自检、公证拒审日志自动抓取以及「staple -> validate -> re-zip -> spctl -> sha256 -> release-metadata.json」顺序闭环。
- 在 `.github/workflows/release.yml` 中实现安全临时钥匙串闭环（取消 300s 超时锁、保留原 user keychains 列表、`if: always()` 还原与清理）、Tag/Commit 严格一致性校验与 `JingYao152/homebrew-tap` 跨仓 `repository_dispatch` 联动。
- 保持 `packaging/homebrew/auracursor.rb` 与 Homebrew 7 规范完全一致，并把所有安全门禁纳入 `scripts/preflight-release.sh`。

### Non-Goals
- 本变更不在本地无证书环境下伪造签名或真实调用 Apple Notary API。
- 本变更不直接修改 `JingYao152/homebrew-tap` 仓库，也不修改现有 Swift 业务源码。

## Decisions

### 1. Entitlements 注入方式与零键白名单
- 在 `app/project.yml` 的 `targets.AuraCursor.settings.base` 设置 `CODE_SIGN_ENTITLEMENTS: AuraCursor.entitlements`，避免使用 XcodeGen 顶层 `entitlements:` 属性（防止每次 `xcodegen generate` 覆盖手写文件）。
- 在 `settings.configs.Release` 下显式设置 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS: NO`，杜绝基础调试 entitlement 混入 Release 归档。
- 在 `scripts/preflight-release.sh` Step 2 中使用 `plutil -lint` 与 Python `plistlib` 双重校验，断言 `app/AuraCursor.entitlements` 顶层为 `dict` 且键数为 `0`。

### 2. 三路公证凭据路由与安全解码
- 路由优先级固定为：① App Store Connect API Key（`APPLE_API_KEY_ID` + `APPLE_API_ISSUER_ID` + `APPLE_API_KEY_PATH` 或 `APPLE_API_KEY_P8_BASE64`）> ② 本地钥匙串 Profile（`NOTARY_PROFILE`）> ③ Apple ID 兜底（`APPLE_ID` + `APPLE_TEAM_ID` + `APPLE_APP_SPECIFIC_PASSWORD`）。
- 若某一凭据族仅提供部分环境变量（残缺组合），脚本立即报错退出而非静默回退；`--require-notarization` 要求既非 `--unsigned` 且路由至上述三条公证模式之一。
- 当传入 `APPLE_API_KEY_P8_BASE64` 时，使用 `/usr/bin/python3` 以 `os.open(..., 0o600)` 与 `base64.b64decode("".join(raw.split()), validate=True)` 原子解码到临时 `.p8` 文件，并在 `EXIT` trap 中彻底删除，规避 macOS/GNU `base64 -D/-d` 差异与权限竞态。

### 3. 公证失败诊断与钉合重打包顺序
- `xcrun notarytool submit ... --output-format json --wait` 执行时临时关闭 `set -e`，捕获退出码与输出文件；通过 Python 解析 `id` 与 `status`。当退出码非 0 或 `status != "Accepted"` 且 `id` 匹配 UUID 正则时，自动调用 `xcrun notarytool log` 输出 Apple 官方诊断日志后非零退出。
- 公证通过后严格按序执行：`stapler staple` → `stapler validate` → 重新 `ditto -c -k --sequesterRsrc --keepParent` 覆盖 `$ZIP_PATH` → `spctl --assess --type execute --verbose=4` → 计算最终 `.sha256` 并写入 `dist/release-metadata.json`。
- 支持可选 `DERIVED_DATA_PATH` 环境变量透传给 `xcodebuild -derivedDataPath`，确保并行 worktree 构建互不污染全局 DerivedData。

### 4. GitHub Actions 双模发版与安全临时钥匙串
- `.github/workflows/release.yml` 监听 `push: tags: ['v*-b*']` 与 `workflow_dispatch`（默认 `publish_release: false`、`require_notarization: false`、`sync_homebrew_tap: true`）。
- 检测到 Developer ID Secrets 齐全时，在 `$RUNNER_TEMP` 创建独立钥匙串并立即 `security set-keychain-settings "$TEMP_KEYCHAIN"` 取消 300s 自动锁，逐行保留原 `security list-keychains -d user` 条目后追加临时钥匙串；`if: always()` 阶段恢复原列表并删除临时钥匙串与 `.p12`/`.p8`。
- 通过 `env:` 传递用户输入与元数据，杜绝 `${{ ... }}` 表达式直接拼入 shell 导致命令注入；仅在真实发布 Release 且 `sync_homebrew_tap == true` 且 `HOMEBREW_TAP_DISPATCH_TOKEN` 非空时发送 `auracursor-release` 事件。

## Risks / Trade-offs
- **风险**：本机无 Developer ID 证书，无法在本地实测真实 Apple Notary 往返。
  **缓解**：通过 `--check-config --self-test` 全分支子 shell 断言、YAML/Bash 静态检查、以及完整 `--unsigned` Hardened Runtime 归档与 `preflight-release.sh` 全量门禁覆盖所有离线可验证路径。
- **风险**：并行 Track A 独占本机 Homebrew 全局锁。
  **缓解**：本轨道全程不调用任何 `brew` 命令，使用 Ruby 语法与字段正则校验 `packaging/homebrew/auracursor.rb`。
