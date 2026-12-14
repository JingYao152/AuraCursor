# Design: 英文主页文档 (`README.en.md`) 与 Step 5 文档预检门禁扩展

## 1. 英文主页信息架构与术语真相源

`README.en.md` 以 `main`（`dd7ed28`）中的 `README.md`、`docs/release-notes-v0.1-b2.md`、`docs/spike-cgs-result.md` 及 `spike/Sources/AuraCursorCore/` 为唯一事实基线，面向海外 macOS 用户与开源开发者采用自然地道的英文技术产品文案（而非逐字直译），并严格保持 100% 能力与参数对齐：

- **顶部徽章与双向语言切换**：
  - 复用 `README.md` 顶部 4 枚徽章（CI、`macOS 15+`、Zero Dependencies、GPL-3.0）；
  - 紧接徽章下方放置 `[简体中文](README.md) | **English**`；同步在 `README.md` 徽章下方放置 `**简体中文** | [English](README.en.md)`。
- **9 种输入格式与离线入门包**：
  - `.cur`、`.ani`、含 `Install.inf` 的文件夹（自动识别 UTF-8 / UTF-16LE / GB18030，只解析不执行脚本）、`.zip`（防 Zip Slip / 软链 / 加密包 / 炸弹包）、macOS `.cape`（导入与导出）、Linux Xcursor、PNG、GIF、`.svg`（1x / 2x / 3x 原生高清渲染）；
  - 离线内置浅色 / 深色矢量入门包（Light / Dark vector starter packs）。
- **13 系统光标角色与校准/二创能力**：
  - 13 个原生 macOS CGS 系统角色（Arrow、I-Beam、Hand、Crosshair、Wait/Busy、Background/`appStarting`、Help、Not Allowed 以及 5 个方向/移动缩放光标），支持整包套用、单角色替换与自由重绑定；
  - Live Cursor Playground + 可视化网格准星（方向键 `1px`、`Shift` + 方向键 `10px` 热点微调，不改原文件）；
  - 纯 CoreGraphics 非破坏性染色 & 柔光阴影、左手镜像模式（Left-Handed Mirror Mode）、动画调速（`0.5×–2.0×`，支持 `.ani` / 多帧 GIF / 动画 Xcursor）、`.cape` 导出；
  - 6 套离线视觉风格预设（对齐 `CursorVisualEffect.stylePresets` ID 与语义：*Original*、*Cyber Cyan*、*Warm Amber*、*High-Contrast Yellow*、*Vector Violet*、*Obsidian Shadow*）、原子批量套用到整套指针包（组内 ≥2 项）或全部已应用系统角色、自动隔离生效中的按应用规则、末尾单次刷新防闪烁、一键批量还原原色与单步原子撤销。
- **自动化场景与零权限热键**：
  - 按应用规则（回退系统默认 / 单光标 / 整套指针包 / 绑定已保存方案），切入生效、离开或删除方案时自动无损还原基线；弹窗内置实时搜索（应用名、Bundle ID、已绑定方案名、动作或预设分类）与后台浅层扫描 `/Applications`、`~/Applications`、`/System/Applications`（最多 2 层、不深入 `.app/Contents/`），零额外权限、零联网；
  - 浅/深色外观联动；
  - 零 TCC 全局热键（默认 `⌘⌥⇧S` 循环切换方案、`⌘⌥⇧R` 一秒紧急恢复系统默认、均支持自定义录制与菜单栏速切上一套方案）与方案级直达全局热键（如 `⌘⌥1`），内置双向冲突保护、系统占用自动回滚，恢复默认系统热键时保留不冲突方案绑定（基于 Carbon `RegisterEventHotKey` 与窗口内局部按键捕获）。
- **下载、安全底线、录屏已知限制与开发打包**：
  - `v0.1-b2` GitHub Releases 链接、`docs/release-notes-v0.1-b2.md`、macOS 15.0 Sequoia+ 要求、未公证测试包 `xattr -cr /Applications/AuraCursor.app` 解除 Gatekeeper 隔离指引；
  - 安全底线（零联网、`~/Library/Application Support/AuraCursor` 本地存储、零 TCC / 零 SIP / 零 `sudo`、`⌘Q` 自动还原 + 崩溃/`kill -9` 次启恢复 + 休眠唤醒与外接显示器校验、脱敏诊断包 JSON 导出）；
  - 录屏/截图与远程桌面限制（静态光标 `screencapture -C` 可见；多帧动画光标受 CoreGraphics 垂直 sprite strip 机制限制，系统截图可能截出整条垂直序列图，QuickTime 等系统录屏存在已知损坏/异常——引用 `docs/spike-cgs-result.md` 2.8 节与 Mousecape #204 并注明 QuickTime 录屏未在本机 Spike 单独实测；部分远程桌面仅显示第 0 帧）与 3 条基于现有能力的实用规避建议；
  - 本地开发（Xcode 16+、XcodeGen、`swift test --disable-sandbox` 100+ 用例、`xcodebuild`）、离线预检（`./scripts/preflight-release.sh` 与 `--quick`）、`.github/workflows/ci.yml`、Release 公证打包（`./scripts/release.sh --unsigned` 与签名公证环境变量）及 `packaging/homebrew/auracursor.rb` / `docs/release-checklist.md`。

## 2. `scripts/preflight-release.sh` 第 5 步门禁扩展设计

在 `scripts/preflight-release.sh` 顶部新增 `README_EN_FILE="$ROOT_DIR/README.en.md"`，并将 Step 5 扩展为三层健壮校验：

1. **文档存在性与可读性前置校验**：在遍历 `"$README_FILE" "$README_EN_FILE" "$CHECKLIST_FILE"` 时先执行 `[[ -f "$doc" && -r "$doc" ]] || fail "Missing or unreadable documentation file: $doc"`，避免缺失或不可读文件被 `grep` 误报为“缺少路径引用”或绕过过时词检测。
2. **统一中英文过时词与三处必需工程路径校验**：
   - 使用 `STALE_DOC_PATTERN='核心三角色|[Cc]ore[[:space:]]+(three|3)[[:space:]]+roles|[Tt]hree[[:space:]]+core[[:space:]]+roles|(^|[^0-9A-Za-z])[vV]1\.1([^0-9.]|\.[^0-9]|\.$|$)'`（同时拦截中文与英文过时三角色表述及大小写 `v1.1`/`V1.1`，避免对 `v1.10`/`v1.1.0` 误报，且在 macOS BSD `grep` 下跨 locale 稳定无多字节 `-i` 兼容隐患）检查上述三份文档；
   - 使用 `grep -Fq` 校验三份文档均包含 `scripts/preflight-release.sh`、`.github/workflows/ci.yml` 与 `packaging/homebrew/auracursor.rb`。
3. **中英文 README 顶部双向语言切换条整行校验**：
   - 分别截取 `README.md` 与 `README.en.md` 前 20 行并使用 `grep -Fxq` 精确校验整行 `**简体中文** | [English](README.en.md)` 与 `[简体中文](README.md) | **English**`（通过 here-string 避免 `pipefail` 下管道 `SIGPIPE`，同时防止切换条残缺、被注释包裹或被挪至文末绕过检查）。

## 3. 隔离边界与验证计划

- 严格在独立 worktree `/Volumes/数据/10-projects/AuraCursor-worktrees/i18n-english-readme`（分支 `gemini/docs/english-readme`）内操作，仅修改授权路径；
- 验证 `bash -n scripts/preflight-release.sh` 与 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/preflight-release.sh --quick` 全绿通过，并补充负向用例验证 Step 5 在缺失互链或出现过时词时能准确以非零退出码拦截；
- 派发独立只读 Gemini Task Subagent 执行 P0/P1/P2 审查，修复全部有效 P0/P1 后运行 `openspec archive add-english-readme` 同步更新主规格并提交到 worktree 分支。
