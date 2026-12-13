# Tasks: 英文主页文档 (`README.en.md`) 与文档预检门禁扩展

## 1. 基线核对与 OpenSpec 变更编写
- [x] 在独立 worktree `/Volumes/数据/10-projects/AuraCursor-worktrees/i18n-english-readme`（分支 `gemini/docs/english-readme`）内锁定独占文件租约，完整阅读 `README.md`、`docs/release-notes-v0.1-b2.md`、`scripts/preflight-release.sh` 与相关核心源码基线。
- [x] 编写 `openspec/changes/add-english-readme/`（`proposal.md`、`design.md`、`tasks.md` 与 `specs/public-beta-release-engineering/spec.md` Delta Spec），并通过 `openspec validate add-english-readme --strict`。

## 2. 英文主页、双向语言切换与 Step 5 门禁实现
- [x] 新建与 `v0.1-b2` 能力 100% 对齐的英文主页 `README.en.md`（含顶部徽章、`[简体中文](README.md) | **English**`、9 种输入格式、离线浅/深色入门包、13 系统角色、Live Cursor Playground 与热点校准、6 套离线视觉预设与原子批量调色/单步撤销、按应用绑定已保存方案与零权限本地应用搜索、零 TCC 全局与方案直达热键、`v0.1-b2` 下载与 `xattr -cr`、安全底线、录屏/截图 sprite strip 已知限制与规避建议、本地构建/预检/CI/公证打包与 Cask 指引）。
- [x] 在 `README.md` 顶部徽章下方添加 `**简体中文** | [English](README.en.md)` 双向语言切换入口。
- [x] 扩展 `scripts/preflight-release.sh` 第 5 步：将 `README.en.md` 纳入文件存在性与可读性、中英文过时词禁令（含数字边界防 `v1.10`/`v1.1.0` 误报）与三处必需工程路径校验，并校验 `README.md` 与 `README.en.md` 顶部前 20 行精确双向语言切换条。

## 3. 门禁验证、独立只读审查与归档提交
- [x] 运行 `bash -n scripts/preflight-release.sh`、`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/preflight-release.sh --quick` 及 Step 5 正/负向边界拦截验证，确认全部 `[PASS]`。
- [x] 派发独立只读 Gemini Task Subagent 逐项审查英文术语准确性与脚本门禁健壮性（0 P0 / 4 P1 / 5 P2），修复全部 4 项 P1 与 5 项 P2 建议并复验全绿。
- [x] 通过 `openspec archive add-english-readme` 归档变更并同步主规格 `openspec/specs/public-beta-release-engineering/spec.md`，确认独占路径零越界后提交至 `gemini/docs/english-readme` 分支，释放 `collab_board` 租约并回报 `done`。
