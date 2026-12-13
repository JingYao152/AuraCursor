# Tasks: Post-`v0.1-b1` 文档对齐、规格修复与 `v0.1-b2` Release Notes

## 1. 规格核对与 OpenSpec 修复
- [x] 阅读 `v0.1-b1` 之后 4 份归档变更、对应 Swift 源码实现、`docs/spike-cgs-result.md` 2.8 节及 `scripts/preflight-release.sh` 第 5 步校验规则。
- [x] 修复 `openspec/specs/track-ab-review-hardening/spec.md` 遗留的 `TBD` 占位符，并确认全仓 `openspec/specs/` 无任何 `TBD`。
- [x] 编写 `openspec/changes/sync-post-b1-docs-and-specs/`（`proposal.md`、`design.md`、`tasks.md` 与 `specs/public-beta-release-engineering/spec.md`）。

## 2. 文档与端到端回归剧本同步
- [x] 更新 `README.md`：补充方案级直达全局快捷键（双向冲突保护）、6 套离线视觉风格预设与原子批量调色/单步撤销、按应用规则绑定已保存方案与本地零权限应用搜索，以及 QuickTime 等录屏/截图兼容性说明与排查建议（100% 兼容 preflight Step 5 门禁）。
- [x] 同步更新 `docs/release-checklist.md` 与 `docs/e2e-computer-use-playbook.md`（纳入上述 3 项高阶能力的发版核验项与 TC-09 / TC-10 / TC-11 端到端回归断言）。
- [x] 新建 `docs/release-notes-v0.1-b2.md`（自 `v0.1-b1` 以来面向用户更新日志、升级指引、Homebrew Cask / `xattr -cr` 说明及 SHA-256 待回填提示）。

## 3. 门禁验证、独立审查与归档
- [x] 在 worktree 内执行 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/preflight-release.sh --quick` 全部 `[PASS]`。
- [x] 派发独立只读审查子代理核对文档与 Swift 源码一致性及门禁兼容性，修复全部有效 P0/P1 问题（6 项 P1 + 2 项 P2 建议）。
- [x] 归档 OpenSpec 变更 `sync-post-b1-docs-and-specs`，提交至 `gemini/docs/post-b1-release-sync`，并在 `collab_board` 释放租约与发布 `done` 汇报。
