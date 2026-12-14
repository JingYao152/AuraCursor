# Proposal: add-notarization-and-tap-pipeline

## Why

AuraCursor 当前已发布 Public Beta `v0.2-b1`（`acaf0dc`），但仍采用本地手工 `--unsigned` 打包与手动回填 Cask 校验和的模式：
1. 缺少显式零特权 `app/AuraCursor.entitlements` 文件与 Release 阶段 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS: NO` 保护，未来接入 Apple Developer ID 公证时存在混入 `get-task-allow` 导致拒审的风险。
2. `scripts/release.sh` 仅支持单一 `NOTARY_PROFILE` 环境变量，缺少 CI 首选的 App Store Connect API Key（`.p8` / Base64）及 Apple ID 兜底路由、公证失败时 `notarytool log` 诊断提取、离线配置自测以及结构化 `dist/release-metadata.json` 输出。
3. 尚未建立基于 Tag / `workflow_dispatch` 的双模自动化发版与 `JingYao152/homebrew-tap` 跨仓 `repository_dispatch` 联动流水线；本地 `packaging/homebrew/auracursor.rb` 与文档中的 Homebrew 安装说明也需要同步至 Homebrew 7 规范（`depends_on macos: :sequoia`、`livecheck`、`caveats` 与真实 Tap 安装命令）。

## What Changes

- 新增零特权空字典 `app/AuraCursor.entitlements`，并在 `app/project.yml` 中配置 `CODE_SIGN_ENTITLEMENTS: AuraCursor.entitlements` 与 Release 级 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS: NO`，重新生成 `app/AuraCursor.xcodeproj/project.pbxproj`。
- 升级 `scripts/release.sh`（100% 向后兼容 `--unsigned` 与 `--skip-tests`），新增 `--require-notarization`、`--check-config [--self-test]`、三路公证凭据优先级路由（API Key > Keychain Profile > Apple ID）、`set +e` 公证失败日志提取、钉合后重打包顺序铁律以及 `dist/release-metadata.json` 元数据输出。
- 新增本地公证钥匙串引导脚本 `scripts/setup-notary-profile.sh`（支持 `--check`、`--store --profile <name>` 与 `--help`）。
- 新增双模自动发版与 Tap 联动工作流 `.github/workflows/release.yml`（含安全临时钥匙串闭环、Tag/Commit 防误覆盖校验、Pre-release 自动标记与 `auracursor-release` 跨仓触发）。
- 将 `packaging/homebrew/auracursor.rb` 字节级同步为 Homebrew 7 规范 Cask 模板，增强 `scripts/preflight-release.sh` 门禁（零键 entitlements 白名单、全部 workflow YAML 校验、`depends_on macos: :sequoia` + `livecheck`、`--check-config --self-test`），并新增中英双语手册 `docs/signing-and-notarization.md` 与同步更新 `README.md`、`README.en.md`、`docs/release-checklist.md`。

## Capabilities

### New Capabilities
- `notarization-pipeline`: 零特权 Hardened Runtime Entitlements、双模签名公证打包脚本、本地公证 Profile 引导工具、双模自动化发版与 Homebrew Tap 跨仓联动工作流以及双语公证配置手册。

### Modified Capabilities
- `public-beta-release-engineering`: 同步更新离线 Preflight 校验门禁、Homebrew 7 Cask 模板规范（`depends_on macos: :sequoia`、`livecheck`、`caveats`）以及双语 README / 发布检查清单中的 Tap 安装与公证指引。

## Impact

- **工程与脚本**：`app/AuraCursor.entitlements`、`app/project.yml`、`app/AuraCursor.xcodeproj/project.pbxproj`、`scripts/release.sh`、`scripts/setup-notary-profile.sh`、`scripts/preflight-release.sh`、`.github/workflows/release.yml`。
- **打包与文档**：`packaging/homebrew/auracursor.rb`、`docs/signing-and-notarization.md`、`README.md`、`README.en.md`、`docs/release-checklist.md`。
- **安全与兼容性**：保持零网络 API、零 TCC 权限、零第三方依赖红线；在无 Developer ID 证书环境中平滑降级为 `--unsigned` Hardened Runtime 归档，不破坏既有本地与 CI 流程。
