# notarization-pipeline Specification

## Purpose
定义 AuraCursor 的零特权 Hardened Runtime Entitlements、Developer ID 与无密钥降级双模签名公证脚本、本地公证 Profile 引导工具、GitHub Actions 自动化发版与 Homebrew Tap 跨仓联动流水线以及双语配置手册的工程与安全规范。

## Requirements

### Requirement: 零特权 Hardened Runtime Entitlements 与注入防护
仓库 MUST 提供空字典 `<dict/>` plist 文件 `app/AuraCursor.entitlements`（零网络、零 TCC/AppleEvents、零 JIT/禁用库校验）。`app/project.yml` MUST 在 `targets.AuraCursor.settings.base` 设置 `CODE_SIGN_ENTITLEMENTS: AuraCursor.entitlements`，不得使用顶层 `entitlements:` 属性，且在 `settings.configs.Release` 下显式设置 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS: NO`。

#### Scenario: XcodeGen 同步后保留空字典 Entitlements 且 Release 禁止基础注入
- **WHEN** 在 `app/` 目录运行 `xcodegen generate` 并检查 `app/AuraCursor.entitlements` 与生成的 `project.pbxproj`
- **THEN** `app/AuraCursor.entitlements` 保持有效空字典 `<dict/>`，且 Release 配置包含 `CODE_SIGN_ENTITLEMENTS = AuraCursor.entitlements` 与 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO`

### Requirement: 双模发布脚本与三路公证凭据路由
`scripts/release.sh` MUST 向后兼容 `--unsigned` 与 `--skip-tests`，新增 `--require-notarization` 与 `--check-config [--self-test]`，并按优先级路由三类公证凭据：App Store Connect API Key（支持 `.p8` 路径或 Python `0o600` 原子 Base64 解码与 `EXIT` 清理）> 本地 `NOTARY_PROFILE` > Apple ID 兜底。残缺凭据组合 MUST 非零退出，严禁回显密钥。

#### Scenario: 离线自检覆盖全部路由模式与残缺凭据拦截
- **WHEN** 执行 `./scripts/release.sh --check-config --self-test`
- **THEN** 脚本零构建、零联网、零密钥回显地在子 shell 中验证 `unsigned`、`developer-id-unnotarized`、`notarized-api-key`、`notarized-profile`、`notarized-apple-id` 及残缺凭据与 `--require-notarization` 拦截分支并全部通过

### Requirement: 公证失败日志提取与钉合重打包顺序
`scripts/release.sh` 提交 `xcrun notarytool submit --output-format json --wait` 时 MUST 临时关闭 `set -e` 捕获退出码与输出，容错解析 JSON 中 `id` 与 `status`；若失败且 `id` 为合法 UUID，MUST 自动调用 `xcrun notarytool log` 输出拒审明细后退出。公证通过后 MUST 依次执行 `stapler staple`、`stapler validate`、重打包 `$ZIP_PATH`、`spctl --assess`、计算 `.sha256` 并输出 `dist/release-metadata.json`。

#### Scenario: 无证书降级构建输出完整元数据并跳过 spctl
- **WHEN** 执行 `./scripts/release.sh --unsigned --skip-tests`
- **THEN** 脚本完成 Hardened Runtime 归档与 `.zip.sha256` 校验，跳过 `notarytool` 与 `spctl`，并写出包含 `version`、`build`、`tag`、`zip_name`、`zip_path`、`sha256`、`signing_mode` 与 `notarized: false` 的 `dist/release-metadata.json`

### Requirement: 本地公证钥匙串引导工具
仓库 MUST 提供可执行脚本 `scripts/setup-notary-profile.sh`，支持 `--check`、`--store --profile <name>` 与 `--help`。`--check` MUST 只读检测本机钥匙串中的 `Developer ID Application` 证书及可选 Profile 配置指引；`--store` MUST 调用 `xcrun notarytool store-credentials`，严禁回显密钥或将凭据写入仓库文件。

#### Scenario: 本机无证书时执行只读环境检查
- **WHEN** 在无 Developer ID 证书的 macOS 主机运行 `./scripts/setup-notary-profile.sh --check`
- **THEN** 脚本不修改任何钥匙串或仓库文件，清晰报告当前证书状态并输出后续配置指引

### Requirement: 双模自动发版与 Homebrew Tap 跨仓联动工作流
仓库 MUST 包含 `.github/workflows/release.yml`，支持 `v*-b*` Tag 推送与 `workflow_dispatch`（`publish_release` 默认 `false`），具备安全临时钥匙串闭环（`set-keychain-settings` 无超时、保留原钥匙串列表、`if: always()` 还原清理）、Tag/Commit 严格一致性防误覆盖校验、`--prerelease` 自动标记，以及在真实发版且配置 `HOMEBREW_TAP_DISPATCH_TOKEN` 时向 `JingYao152/homebrew-tap` 发送 `auracursor-release` 事件。

#### Scenario: workflow_dispatch 默认演练模式不修改 Release 且不触发 Tap 联动
- **WHEN** 以默认参数（`publish_release=false`）手动触发 `.github/workflows/release.yml`
- **THEN** 工作流执行单测、快速预检与双模构建打包并上传 Actions Artifact，但绝不创建或修改 GitHub Release，也不发送 `homebrew-tap` 跨仓派发事件

### Requirement: 双语签名公证配置手册
仓库 MUST 提供中英双语手册 `docs/signing-and-notarization.md`，完整说明 Developer ID `.p12` 导出、App Store Connect `.p8` API Key 创建、GitHub Actions Secrets 清单、本地 `setup-notary-profile.sh` 钥匙串配置、严禁本地使用明文密码环境变量的安全提示，以及 `HOMEBREW_TAP_DISPATCH_TOKEN` 最小权限 Fine-grained PAT 配置步骤。

#### Scenario: 维护者按双语手册完成 CI 与本地公证配置
- **WHEN** 维护者查阅 `docs/signing-and-notarization.md`
- **THEN** 可获得中英双语对照的 Secrets 清单、最小权限 PAT 范围、本地 Profile 引导命令与安全禁令说明
