## MODIFIED Requirements

### Requirement: README 与发布检查清单对齐当前产品能力
`README.md` 与 `docs/release-checklist.md` MUST 准确反映 AuraCursor 当前已实现的 Public Beta 能力（13 角色系统替换与实时重绑定、多格式导入/导出、左手镜像、按应用规则与已保存方案绑定及零权限本地应用搜索、浅深外观联动、ANI 调速、CoreGraphics 非破坏性染色/柔光阴影、6 套离线视觉风格预设与整包/已应用角色原子批量调色及单步撤销、离线双主题入门包、零 TCC 自定义全局热键与方案级直达热键及双向冲突保护、菜单栏上一套方案速切），包含 QuickTime 等系统录屏/截图与远程桌面下自定义 CGS 光标及多帧动画光标的表现说明与基于现有功能的排查建议，以及完整的 CI、preflight 脚本与 Homebrew Cask 流程。

#### Scenario: 审阅 README 与 release-checklist 均无过时表述且包含完整工程化入口
- **WHEN** 检索或审阅 `README.md` 与 `docs/release-checklist.md`
- **THEN** 两份文档均不再包含 `核心三角色` 或 `v1.1` 过时字样，且均包含 `scripts/preflight-release.sh`、`.github/workflows/ci.yml` 与 `packaging/homebrew/auracursor.rb` 的准确使用指引

#### Scenario: 审阅 post-v0.1-b1 高阶能力与录屏兼容性说明
- **WHEN** 审阅 `README.md` 与 `docs/release-checklist.md` 的功能及安全/常见问题章节
- **THEN** 两份文档均准确覆盖方案级直达热键（双向冲突保护）、6 套离线风格预设与原子批量调色/单步撤销、按应用规则绑定已保存方案与本地零权限应用搜索，以及 QuickTime 等录屏/截图下自定义 CGS 光标与多帧动画光标的表现说明及规避建议

## ADDED Requirements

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
