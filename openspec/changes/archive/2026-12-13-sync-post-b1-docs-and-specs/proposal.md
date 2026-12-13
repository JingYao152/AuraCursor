## Why

自 Public Beta `v0.1-b1` 发布以来，AuraCursor 已连续归档落地 4 项面向日常高频使用的新特性及配套代码审查加固（`customizable-global-hotkeys`、`per-scheme-hotkeys`、`batch-visual-effects`、`app-rules-scheme-and-search` 与提交 `23fd759`），但对外文档、规格元数据与发版验证材料存在滞后：
- `openspec/specs/track-ab-review-hardening/spec.md` 第 4 行仍残留归档自动生成的 `TBD` 占位符，影响全仓规格完整性；
- `README.md` 尚未补充方案级直达全局快捷键（双向冲突保护）、6 套离线视觉风格预设与原子批量调色/单步撤销、按应用规则绑定已保存方案与本地零权限应用搜索，也缺少 QuickTime 等系统录屏/截图下自定义 CGS 光标与多帧动画光标的表现说明及排查建议；
- `docs/release-checklist.md` 与 `docs/e2e-computer-use-playbook.md` 尚未覆盖上述新增高阶能力的发版核验项与端到端回归断言；
- 缺少面向用户的 `docs/release-notes-v0.1-b2.md` 更新日志、升级指引与 SHA-256 待回填模板。

## What Changes

- 修复 `openspec/specs/track-ab-review-hardening/spec.md` 的 `## Purpose` 段落，消除全仓 `openspec/specs/` 残留的 `TBD`；
- 更新 `openspec/specs/public-beta-release-engineering/spec.md`，将 `v0.1-b1` 之后的高阶能力、录屏兼容性说明、端到端回归剧本与 `v0.1-b2` Release Notes 同步纳入发布工程文档要求；
- 更新 `README.md`，补齐方案级直达热键、离线视觉预设与原子批量调色/单步撤销、按应用规则绑定方案与零权限本地应用搜索，并依据 `docs/spike-cgs-result.md` 第 2.8 节实测结论补充录屏/截图与远程桌面兼容性说明及排查建议；
- 同步更新 `docs/release-checklist.md` 与 `docs/e2e-computer-use-playbook.md`（追加 TC-09 / TC-10 / TC-11 端到端回归用例与汇总行）；
- 新增 `docs/release-notes-v0.1-b2.md`，完整整理自 `v0.1-b1` 以来的用户向变更、升级与安装指引（含 Homebrew Cask 与未公证包 `xattr -cr` 说明）及 SHA-256 待回填位置提示。

## Non-goals

- 不修改任何 Swift 业务源码、测试源码、工程配置、脚本或 Homebrew Cask（严守并行分支独占文件边界：`app/**`、`spike/**`、`scripts/**`、`packaging/**` 均保持只读）；
- 不提前修改 `v0.1-b2` 版本号或触发实际打包/发版，仅准备文档与待回填位；
- 不编造未实现的“录屏自动检测/录屏模式开关”等功能，所有排查建议严格基于当前已落地能力与 `docs/spike-cgs-result.md` 实测结论。

## Capabilities

### New Capabilities
- 无

### Modified Capabilities
- `public-beta-release-engineering`: 同步 `v0.1-b1` 之后新特性与录屏兼容性说明至 `README.md`、`docs/release-checklist.md`、`docs/e2e-computer-use-playbook.md` 与 `docs/release-notes-v0.1-b2.md`，并要求全仓 OpenSpec 主规格不含 `TBD` 占位符。
- `track-ab-review-hardening`: 补全 `## Purpose` 段落，消除归档残留的 `TBD` 文本。

## Impact

- `openspec/specs/track-ab-review-hardening/spec.md`（修复 `## Purpose`）
- `openspec/specs/public-beta-release-engineering/spec.md`（同步文档与发版说明要求）
- `README.md`（补充 post-`v0.1-b1` 能力与录屏/截图兼容性说明，保持兼容 `scripts/preflight-release.sh` 第 5 步门禁）
- `docs/release-checklist.md`（补充 3 项新增高阶能力与录屏说明核验项，保持兼容 preflight 第 5 步门禁）
- `docs/e2e-computer-use-playbook.md`（新增 TC-09 / TC-10 / TC-11 端到端回归用例）
- `docs/release-notes-v0.1-b2.md`（新建 `v0.1-b2` 面向用户发版说明）
