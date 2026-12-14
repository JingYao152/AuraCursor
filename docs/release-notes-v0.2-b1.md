# AuraCursor v0.2-b1 Release Notes（Public Beta — 中英双语版 / Bilingual Edition）

**语言导航 / Language**: [简体中文](#cn-release-notes) | [English](#en-release-notes) | [SHA-256 Checksum](#sha256-checksum)

---

<a id="cn-release-notes"></a>

## 🇨🇳 简体中文发行说明

> **发布状态**：已通过完整离线打包预检（Tag `v0.2-b1`，产物 `AuraCursor-0.2-b1-macos.zip` 已完成 Hardened Runtime 签名校验、6 张编译态 `.lproj/*.strings` 校验与 SHA-256 完整性核验；若后续使用 Apple Developer ID 重新签名公证，请同步刷新文末与 `packaging/homebrew/auracursor.rb` 的 SHA-256）。  
> **系统要求**：**macOS 15.0 Sequoia 及以上**（Apple Silicon 已实机验证；零第三方依赖、完全本地离线、零 TCC 隐私权限弹窗）。

### ✨ 自 `v0.1-b2` 以来的核心新特性

#### 1. 全量中英双语界面与核心域国际化（String Catalog）
- **应用界面三表分治（544 个双语键 / 1,088 个翻译单元）**：基于原生 Xcode String Catalog 构建 `Shell.xcstrings`（226 键）、`Sheets.xcstrings`（124 键）与 `Controller.xcstrings`（194 键），完整覆盖左侧素材库、右侧 Live Cursor Playground、像素级热点校准面板、底部视觉检查器、顶部工具栏、常驻菜单栏、首次启动安全说明、偏好设置、全局热键录制器、按应用自动规则、导入/导出/转换向导以及全部运行时提示与异常恢复横幅，`app/Sources/` 业务代码实现零硬编码中文残留。
- **核心模型与全 9 种解析器错误双语化**：`AuraCursorCore` 与 `AuraSpike` 全面接入线程安全双层本地化上下文（`AuraLocalizationContext`），完整本地化全部 `CursorRole` 角色名称与说明、内置离线浅/深色矢量入门包名称、6 套离线 CoreGraphics 视觉风格预设与染色预设、推荐按应用规则分类，以及 `CursorEngine` 与全部 **9 类光标/图像格式解析及导入器**（`.cur`、`.ani`、`.svg`、`Install.inf`、文件夹导入器、`.zip` 安全解压与包导入器、`.cape`、Linux Xcursor、PNG/GIF 转换器）的用户向错误提示。

#### 2. 免重启三态语言实时切换（跟随系统 / 简体中文 / English）
- **双入口即点即切**：主窗口顶部工具栏（「生命周期与安全 / Lifecycle & Safety」菜单）与系统菜单栏常驻面板均内置自解释语言切换菜单，支持在 **跟随系统 (System)**、**简体中文** 与 **English** 之间一键切换。
- **零中断实时刷新**：切换语言后主窗口、`MenuBarExtra`、引擎健康状态提示、登录项状态文案以及当前激活的异常退出恢复横幅均立即刷新，无需重启应用，更不会中断当前已生效的系统自定义光标。
- **平滑升级与跨区 Locale 精准识别**：`AuraPreferences.appLanguage` 向后兼容旧版 `preferences.json`（从 `v0.1-b1` / `v0.1-b2` 升级后自动默认 `.system`）；系统语言解析严格按主语言子标签匹配（避免 `en-CN` 等英语+中国地区设置被误判为中文），并将控制器内重复导入提示与批量调色来源判断全面重构为语言无关的状态字段。

#### 3. 英文仓库主页与发布门禁加固
- **中英双语文档镜像对齐**：新增地道完整的英文主页 [`README.en.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b1/README.en.md)，与中文 [`README.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b1/README.md) 顶部提供双向一键语言切换入口。
- **126 项双语回归单测与预检门禁升级**：核心与国际化单元测试扩充至 **126 项**（新增 15 项 `LocalizationTests`，在 `zh-Hans` 与 `en_US.UTF-8` 双语言环境下 100% 通过，覆盖多线程并发语言隔离与占位符一致性）；`scripts/preflight-release.sh` 新增双语主页互链门禁、`openspec/specs/` 零 `TBD` 占位符门禁，以及归档 `.app` 包内全部 6 个 `{zh-Hans,en}.lproj/{Shell,Sheets,Controller}.strings` 编译产物的 `plutil -lint` 强校验。

### 📹 已知限制：录屏、截图与远程桌面表现
- **静态自定义光标（`.cur` / 单帧 PNG / SVG）**：在 macOS 15 实测中，系统截图（`screencapture -C`）可正常捕获自定义静态光标。
- **多帧动画光标（`.ani` / 动态 GIF / 动画 Xcursor）**：受 macOS CoreGraphics 垂直多帧图集（sprite strip）机制限制，系统截图可能截出整条垂直序列图，QuickTime Player 等系统录屏存在已知的光标画面异常问题（详见 [`docs/spike-cgs-result.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b1/docs/spike-cgs-result.md) 第 2.8 节及 [Mousecape #204](https://github.com/alexzielenski/Mousecape/issues/204)）；部分远程桌面软件仅渲染第 0 帧。
- **实用规避建议**：录屏或截图前可通过**方案直达快捷键**、`⌘⌥⇧S` 或菜单栏快速切换至静态光标方案（或按 `⌘⌥⇧R` 临时还原系统默认）；也可在**按应用规则**中为 QuickTime Player、OBS 等录屏软件配置进入自动回退系统默认或切换静态方案、离开自动恢复。

### ⬆️ 安装与升级指引
1. **退出旧版**：若正在运行 `v0.1-b1` 或 `v0.1-b2`，请先按 `⌘Q`（或在菜单栏点击「退出 AuraCursor」）正常退出以还原系统默认光标。
2. **覆盖安装**：下载 `AuraCursor-0.2-b1-macos.zip`，解压后将 `AuraCursor.app` 拖入 `/Applications`。
3. **解除未公证测试包 Gatekeeper 隔离**（首次打开若被 macOS 拦截，在终端执行一次即可）：
   ```bash
   xattr -cr /Applications/AuraCursor.app
   ```
4. **数据 100% 向后兼容**：`~/Library/Application Support/AuraCursor` 下的本地素材库、方案、按应用规则与快捷键配置自动无损继承。仓库亦同步更新了 Homebrew Cask 模板 [`packaging/homebrew/auracursor.rb`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b1/packaging/homebrew/auracursor.rb)（`version "0.2,1"`）。

---

<a id="en-release-notes"></a>

## 🌐 English Release Notes

> **Release Status**: Passed full offline preflight verification (tag `v0.2-b1`; `AuraCursor-0.2-b1-macos.zip` verified with Hardened Runtime `codesign --verify --deep --strict`, all 6 compiled `.lproj/*.strings` tables linted, and SHA-256 checksum confirmed. If re-signing and notarizing with an Apple Developer ID certificate, update the SHA-256 below and in `packaging/homebrew/auracursor.rb`).  
> **System Requirements**: **macOS 15.0 Sequoia or later** (verified on Apple Silicon; zero third-party dependencies, 100% offline, zero TCC privacy prompts).

### ✨ What's New Since `v0.1-b2`

#### 1. Full Simplified Chinese & English Bilingual Localization (String Catalog)
- **3 Modular Xcode String Catalogs (544 bilingual keys / 1,088 translated units)**: Built cleanly across `Shell.xcstrings` (226 keys), `Sheets.xcstrings` (124 keys), and `Controller.xcstrings` (194 keys), localizing every surface of the app—library sidebar, Live Cursor Playground, pixel-level hotspot calibration grid, visual inspector, main toolbar, persistent menu bar popover, first-launch safety disclosure, preferences, zero-TCC hotkey recorder, per-app rules, import/export/converter sheets, and runtime status or crash-recovery banners—with zero hardcoded CJK strings remaining in `app/Sources/`.
- **Core Domain & All 9 Format Parsers Localized**: `AuraCursorCore` and `AuraSpike` now route user-facing text through a thread-safe dual-tier `AuraLocalizationContext`, localizing all `CursorRole` titles and descriptions, built-in offline Light/Dark SVG starter packs, 6 offline CoreGraphics visual style presets and tint presets, recommended per-app rule presets, `CursorEngine` error descriptions, and all **9 cursor/image parsers & importers** (`.cur`, `.ani`, `.svg`, `Install.inf`, folder pack importer, `.zip` archive reader & importer, `.cape`, Linux Xcursor, and PNG/GIF converter).

#### 2. Live Non-Restart Three-State Language Switching (System / 简体中文 / English)
- **Dual-Entry Self-Evident Switcher**: Switch between **System (跟随系统)**, **简体中文**, and **English** anytime from either the main window toolbar (**Lifecycle & Safety** menu) or the menu bar popover.
- **Zero-Interruption Live Refresh**: Toggling language refreshes the main window, `MenuBarExtra`, engine health notices, login-item status labels, and active crash-recovery banners immediately—no app restart required and zero interruption to active system cursors.
- **Seamless Upgrade & Primary-Subtag Locale Resolution**: `AuraPreferences.appLanguage` decodes backward-compatibly from existing `v0.1-b1` / `v0.1-b2` `preferences.json` files (defaulting cleanly to `.system`), matches primary language subtags accurately (preventing cross-region locales like `en-CN` from misrouting to Chinese), and replaces string-prefix checks in controller flows with language-agnostic state fields.

#### 3. English Repository Homepage & Hardened Preflight Gates
- **Mirrored Bilingual Documentation**: Added the full English homepage [`README.en.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b1/README.en.md) paired with [`README.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b1/README.md) via a top bidirectional language switcher bar.
- **126 Bilingual Unit Tests & Stronger Release Gates**: Expanded the automated XCTest suite to **126 tests** (including 15 new `LocalizationTests` covering thread-isolated concurrent language overrides and placeholder parity, passing 100% under both `zh-Hans` and `en_US.UTF-8` locales). Hardened `scripts/preflight-release.sh` with bidirectional README link checks, zero-`TBD` OpenSpec spec enforcement, and `plutil -lint` verification across all 6 compiled `{zh-Hans,en}.lproj/{Shell,Sheets,Controller}.strings` tables inside the archived `.app` bundle.

### 📹 Known Limitations: Screen Recording, Screenshots & Remote Desktop
- **Static custom cursors (`.cur` / single-frame PNG / SVG)**: Verified on macOS 15—native screenshots (`screencapture -C`) capture custom static cursors normally.
- **Multi-frame animated cursors (`.ani` / animated GIF / animated Xcursor)**: Because macOS registers animated cursors via a vertical CoreGraphics **sprite strip**, native screenshots may capture the full vertical strip, and system recorders like QuickTime Player have a known macOS cursor rendering limitation (see [`docs/spike-cgs-result.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b1/docs/spike-cgs-result.md) Section 2.8 and [Mousecape #204](https://github.com/alexzielenski/Mousecape/issues/204)). Some remote desktop clients display frame 0 only.
- **Practical workarounds**: Switch to a static cursor scheme via your **direct scheme hotkey**, `⌘⌥⇧S`, or the menu bar (or press `⌘⌥⇧R` to temporarily restore macOS defaults) before recording, or configure a **Per-App Rule** for QuickTime Player / OBS to automatically revert to system defaults or apply a static scheme while focused.

### ⬆️ Installation & Upgrade Guide
1. **Quit previous version**: If running `v0.1-b1` or `v0.1-b2`, quit normally via `⌘Q` (or click **Quit AuraCursor** in the menu bar) so system default cursors are restored cleanly.
2. **Install**: Download `AuraCursor-0.2-b1-macos.zip`, unzip it, and drag `AuraCursor.app` into `/Applications` (replacing any older build).
3. **Clear Gatekeeper quarantine on unnotarized beta builds** (run once in Terminal if macOS blocks first launch):
   ```bash
   xattr -cr /Applications/AuraCursor.app
   ```
4. **100% backward-compatible user data**: Your local library, saved schemes, per-app rules, and hotkeys under `~/Library/Application Support/AuraCursor` carry over automatically. The Homebrew Cask template [`packaging/homebrew/auracursor.rb`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b1/packaging/homebrew/auracursor.rb) has also been updated to `version "0.2,1"`.

---

<a id="sha256-checksum"></a>

## 🔐 产物校验和 / Artifact Checksum (SHA-256)

> 注 / Note：以下为本地 `--unsigned`（Ad-hoc + Hardened Runtime）发行预检包 `AuraCursor-0.2-b1-macos.zip` 的 SHA-256（已同步写入 `packaging/homebrew/auracursor.rb`）。  
> SHA-256 below corresponds to the `--unsigned` (Ad-hoc + Hardened Runtime) release archive `AuraCursor-0.2-b1-macos.zip` and matches `packaging/homebrew/auracursor.rb`.

| 产物文件名 / Artifact | SHA-256 |
|---|---|
| `AuraCursor-0.2-b1-macos.zip` | `14760dd96d43188c2e12df89376ecad40078b347a90c43a8b64c83d2047b763b` |

校验命令 / Verify after download:

```bash
shasum -a 256 -c AuraCursor-0.2-b1-macos.zip.sha256
```
