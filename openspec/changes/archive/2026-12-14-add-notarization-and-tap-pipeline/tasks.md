# Tasks: add-notarization-and-tap-pipeline

## 1. Entitlements 与 Xcode 工程配置
- [x] 1.1 创建零特权空字典 `app/AuraCursor.entitlements`
- [x] 1.2 更新 `app/project.yml`（新增 `CODE_SIGN_ENTITLEMENTS: AuraCursor.entitlements` 与 Release 级 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS: NO`）并运行 `xcodegen generate` 同步 `project.pbxproj`

## 2. 发布脚本与本地公证引导工具
- [x] 2.1 升级 `scripts/release.sh`：新增 `--require-notarization`、`--check-config [--self-test]`、三路公证凭据路由、Python `0o600` Base64 解码与 `EXIT` 清理、公证失败 `notarytool log` 诊断、钉合后重打包与 `spctl` 校验、`dist/release-metadata.json` 输出及 `DERIVED_DATA_PATH` 支持
- [x] 2.2 新建可执行脚本 `scripts/setup-notary-profile.sh`（支持 `--check`、`--store --profile <name>`、`--help`）

## 3. 自动化发版与 Tap 联动工作流
- [x] 3.1 新建 `.github/workflows/release.yml`：实现双模构建、安全临时钥匙串闭环、Tag/Commit 防误覆盖校验、Pre-release 发布与 `JingYao152/homebrew-tap` `auracursor-release` 跨仓联动

## 4. Cask 同步、Preflight 增强与双语文档
- [x] 4.1 将 `packaging/homebrew/auracursor.rb` 字节级同步为 Homebrew 7 规范 Cask 模板
- [x] 4.2 增强 `scripts/preflight-release.sh`：Step 2 零键 entitlements 白名单校验、Step 4 适配 `depends_on macos: :sequoia` + `livecheck`、全量 `.github/workflows/*.yml` YAML 校验及 `./scripts/release.sh --check-config --self-test`
- [x] 4.3 新建中英双语手册 `docs/signing-and-notarization.md`，并更新 `README.md`、`README.en.md` 与 `docs/release-checklist.md`

## 5. 门禁验证、独立审查与归档
- [x] 5.1 运行完整 `scripts/preflight-release.sh` 与 `en_US.UTF-8` 下 `swift test --disable-sandbox`，验证 `openspec validate --strict` 零警告
- [x] 5.2 完成独立只读子代理 P0/P1/P2 审查并修复所有 P0/P1 问题，复跑预检并清理 worktree 内 `dist/`
- [x] 5.3 归档 OpenSpec 变更 `add-notarization-and-tap-pipeline` 并在 `gemini/feat/notarization-pipeline` 分支提交
