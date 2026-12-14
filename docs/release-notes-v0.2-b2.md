# AuraCursor v0.2-b2 Release Notes（Public Beta — 真机稳定性加固与离线版本检查 / Hardware QA Hardening & Tap Release）

**语言导航 / Language**: [简体中文](#cn-release-notes) | [English](#en-release-notes) | [SHA-256 Checksum](#sha256-checksum)

---

<a id="cn-release-notes"></a>

## 🇨🇳 简体中文发行说明

> **发布状态**：已通过完整离线打包预检与 Mac mini M4（macOS 15.8.1 · 多屏 Retina）真机 WindowServer 验收（Tag `v0.2-b2`，Universal 归档包 `AuraCursor-0.2-b2-macos.zip` 已完成 Hardened Runtime 签名校验、6 张编译态 `.lproj/*.strings` 校验与 SHA-256 完整性核验；若后续使用 Apple Developer ID 重新签名公证，请同步刷新文末与 `packaging/homebrew/auracursor.rb` 的 SHA-256）。  
> **系统要求**：**macOS 15.0 Sequoia 及以上**（Apple Silicon 已实机验证；零第三方依赖、完全本地离线、零 TCC 隐私权限弹窗）。

### ✨ 自 `v0.2-b1` 以来的核心升级与真机修复

#### 1. macOS 15 WindowServer 13 角色并发与超长动画光标真机修复
- **修复 `CoreCursorUnregisterAll` 误注销系统角色（P0）**：移除 `CursorEngine` 刷新路径中会将 WindowServer 全部 10 个 `com.apple.cursor.*` 系统角色（手型、十字准星、禁止、后台运行、帮助及 5 类窗口缩放/移动光标）注销为错误码 `1007` 的 `CoreCursorUnregisterAll` 调用，仅保留无损种子缓存刷新（`CoreCursorSet(0..<44)`）；实机验证 **13/13 系统光标角色**并发自定义、正常退出 100% 还原及 `kill -9` 强杀首启自愈全部零偏差通过。
- **适配 macOS 15 WindowServer 动画光标 24 帧硬上限（`CGSAnimationClamper`，P0）**：真机探测确认 `CGSRegisterCursorWithImages` 对 `>= 25` 帧的动画注册固定返回 `CGError 1000`。新增 `CGSAnimationClamper` 在 CGS 注册与系统快照恢复边界自动将超过 24 帧的纵向 sprite strip 等周期重采样至 `24` 帧（保留非均匀帧停顿比例并兼容灰度/索引色位图）：
  - 超过 24 帧的 `.ani` / 动态 GIF / 动画 Xcursor 光标现可以 24 帧 `1x+2x` 高清动画流畅生效，不再退化为单帧静态图；
  - 修复自定义等待光标（`Wait`）后无法写回系统原生 30 帧旋转彩球快照的问题，现以原尺寸 `24×24`、原热点 `(12,11)`、原生 `1x/2x/10x` 三倍率及恒定 `0.5s/圈` 周期无损恢复。
- **CLI 冷启动 `--open <path> --apply` 与启动首帧按应用规则加固**：将 `--apply` 串联至异步导入队列完成回调（并对显式 `--apply` 免除重复单文件弹窗阻塞）；新增延后 `0.2s` 的启动前台应用规则评估，兼顾双击交互启动与后台登录项静默启动场景。

#### 2. 独立 Homebrew Tap（`JingYao152/tap`）与双模公证发版基础设施
- **官方 Homebrew Tap 上线**：现已支持通过独立公开 Tap 仓库 [`JingYao152/homebrew-tap`](https://github.com/JingYao152/homebrew-tap) 一键安装与升级（适配 Homebrew 7 Tap 信任机制、`livecheck` 与完整卸载清理 `zap`）。
- **零特权白名单与双模 Developer ID 公证流水线**：落地零键白名单 [`app/AuraCursor.entitlements`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b2/app/AuraCursor.entitlements)（空 `<dict/>` + `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO`）、三路凭据 `scripts/release.sh`（18 项离线自检）、双模 `.github/workflows/release.yml` 及双语签名手册 [`docs/signing-and-notarization.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b2/docs/signing-and-notarization.md)。

#### 3. 轻量级离线优先手动版本检查入口与 130 项双语单测
- **三处手动检查更新入口（应用本体 0 网络请求）**：在 macOS 顶部 `AuraCursor` 应用菜单、主窗口工具栏「生命周期与安全」菜单及菜单栏常驻面板新增双语 **「检查更新（当前 v0.2-b2）…」** 入口；应用二进制内不引入任何 `URLSession` / `NWConnection` 网络代码，仅在用户主动点击时调用系统默认浏览器打开官方 GitHub Releases 页面。
- **130 项中英双语单元测试**：核心解析、动画重采样、版本标签语义对比、国际化并发隔离与隐私脱敏单元测试扩充至 **130 项**（`zh-Hans` 与 `en_US.UTF-8` 双环境 100% 通过）。

### 📹 已知限制：录屏、截图与远程桌面表现
- **静态自定义光标（`.cur` / 单帧 PNG / SVG）**：在 macOS 15 实测中，系统截图（`screencapture -C`）可正常捕获自定义静态光标。
- **多帧动画光标（`.ani` / 动态 GIF / 动画 Xcursor）**：受 macOS CoreGraphics 垂直多帧图集（sprite strip）机制限制，系统截图可能截出整条垂直序列图，QuickTime Player 等系统录屏存在已知的光标画面异常问题（详见 [`docs/spike-cgs-result.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b2/docs/spike-cgs-result.md) 第 2.8 节及 [Mousecape #204](https://github.com/alexzielenski/Mousecape/issues/204)）；部分远程桌面软件仅渲染第 0 帧。
- **实用规避建议**：录屏或截图前可通过**方案直达快捷键**、`⌘⌥⇧S` 或菜单栏快速切换至静态光标方案（或按 `⌘⌥⇧R` 临时还原系统默认）；也可在**按应用规则**中为 QuickTime Player、OBS 等录屏软件配置进入自动回退系统默认或切换静态方案、离开自动恢复。

### ⬆️ 安装与升级指引
- **方式 A — Homebrew Tap 安装或升级（推荐）**：
  ```bash
  # 首次安装
  brew tap JingYao152/tap
  brew trust --tap JingYao152/tap
  brew install --cask JingYao152/tap/auracursor

  # 已安装旧版升级
  brew update && brew upgrade --cask JingYao152/tap/auracursor
  ```
- **方式 B — 手动下载预编译包**：
  1. 若正在运行旧版，请先按 `⌘Q`（或在菜单栏点击「退出 AuraCursor」）正常退出以还原系统默认光标。
  2. 下载 `AuraCursor-0.2-b2-macos.zip`，解压后将 `AuraCursor.app` 拖入 `/Applications`。
  3. 首次打开未公证测试包若被 macOS Gatekeeper 拦截，在终端执行一次：
     ```bash
     xattr -cr /Applications/AuraCursor.app
     ```
  4. `~/Library/Application Support/AuraCursor` 下的本地素材库、方案、按应用规则、语言偏好与快捷键配置 100% 向后兼容继承。仓库同步更新了 Cask 模板 [`packaging/homebrew/auracursor.rb`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b2/packaging/homebrew/auracursor.rb)（`version "0.2,2"`）。

---

<a id="en-release-notes"></a>

## 🌐 English Release Notes

> **Release Status**: Passed full offline preflight verification and physical Mac mini M4 (macOS 15.8.1 · multi-display Retina) WindowServer QA (tag `v0.2-b2`; Universal archive `AuraCursor-0.2-b2-macos.zip` verified with Hardened Runtime `codesign --verify --deep --strict`, all 6 compiled `.lproj/*.strings` tables linted, and SHA-256 checksum confirmed. If re-signing and notarizing with an Apple Developer ID certificate, update the SHA-256 below and in `packaging/homebrew/auracursor.rb`).  
> **System Requirements**: **macOS 15.0 Sequoia or later** (verified on Apple Silicon; zero third-party dependencies, 100% offline, zero TCC privacy prompts).

### ✨ What's New Since `v0.2-b1`

#### 1. Real-Device macOS 15 WindowServer Multi-Role & High-Frame Animation Fixes
- **Preserved All 10 `com.apple.cursor.*` System Roles (`CoreCursorUnregisterAll` Removal, P0)**: Removed the destructive `CoreCursorUnregisterAll` call from `CursorEngine` cache refresh while retaining `CoreCursorSet(0..<44)` seed flushing. Verified on physical hardware that all **13/13 system cursor roles** register concurrently, restore losslessly on clean exit, and self-heal on first launch after `kill -9` (`SIGKILL`).
- **Adapted to macOS 15 WindowServer's 24-Frame Animated Cursor Ceiling (`CGSAnimationClamper`, P0)**: Hardware probing confirmed that `CGSRegisterCursorWithImages` rejects `frameCount >= 25` with `CGError 1000`. Added `CGSAnimationClamper` at both registration and snapshot-restore boundaries to downsample `>24`-frame vertical sprite strips to `24` frames while preserving relative non-uniform frame hold proportions, grayscale/indexed bitmap compatibility, and exact total cycle duration:
  - Animated `.ani` / GIF / Xcursor assets with more than 24 frames now animate smoothly at 24 frames (`1x+2x` HiDPI) instead of degrading to a static first-frame fallback;
  - Restoring a customized macOS `Wait` cursor now writes back Apple's native `24×24` `(12,11)` `1x/2x/10x` spinning beachball snapshot cleanly at an identical `0.5s` per-revolution period instead of failing with `CGError 1000`.
- **CLI `--open <path> --apply` & Startup Per-App Rule Hardening**: Sequenced `--apply` onto the async import completion callback (bypassing duplicate single-file modal stalls for explicit `--apply` runs) and added a `0.2s` post-launch frontmost app rule check that covers background Login Item launches without racing interactive activation.

#### 2. Standalone Homebrew Tap (`JingYao152/tap`) & Dual-Mode Notarization Pipeline
- **Official Homebrew Tap Live**: Install and upgrade directly from [`JingYao152/homebrew-tap`](https://github.com/JingYao152/homebrew-tap), complete with Homebrew 7 tap trust support, `:github_releases` `livecheck`, and full `zap` cleanup.
- **Zero-Key Entitlements Whitelist & Dual-Mode Developer ID Pipeline**: Added a strict zero-key `<dict/>` [`app/AuraCursor.entitlements`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b2/app/AuraCursor.entitlements) (`CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO`), 3-route credential `scripts/release.sh` (18 offline self-tests), dual-mode `.github/workflows/release.yml`, and bilingual manual [`docs/signing-and-notarization.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b2/docs/signing-and-notarization.md).

#### 3. Offline-First Manual Update Check Entry & 130 Bilingual Unit Tests
- **Zero-Network Manual Update Check Entry**: Added **Check for Updates (Current v0.2-b2)…** across the macOS `AuraCursor` app menu, main toolbar (**Lifecycle & Safety** menu), and menu bar popover. The app binary contains zero `URLSession` or `NWConnection` networking code—clicking opens the official GitHub Releases page in your default browser via `NSWorkspace`.
- **130 Bilingual Unit Tests**: Expanded the XCTest suite to **130 tests** passing 100% under both `zh-Hans` and `en_US.UTF-8` locales.

### 📹 Known Limitations: Screen Recording, Screenshots & Remote Desktop
- **Static custom cursors (`.cur` / single-frame PNG / SVG)**: Verified on macOS 15—native screenshots (`screencapture -C`) capture custom static cursors normally.
- **Multi-frame animated cursors (`.ani` / animated GIF / animated Xcursor)**: Because macOS registers animated cursors via a vertical CoreGraphics **sprite strip**, native screenshots may capture the full vertical strip, and system recorders like QuickTime Player have a known macOS cursor rendering limitation (see [`docs/spike-cgs-result.md`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b2/docs/spike-cgs-result.md) Section 2.8 and [Mousecape #204](https://github.com/alexzielenski/Mousecape/issues/204)). Some remote desktop clients display frame 0 only.
- **Practical workarounds**: Switch to a static cursor scheme via your **direct scheme hotkey**, `⌘⌥⇧S`, or the menu bar (or press `⌘⌥⇧R` to temporarily restore macOS defaults) before recording, or configure a **Per-App Rule** for QuickTime Player / OBS to automatically revert to system defaults or apply a static scheme while focused.

### ⬆️ Installation & Upgrade Guide
- **Option A — Homebrew Tap (Recommended)**:
  ```bash
  # Fresh install
  brew tap JingYao152/tap
  brew trust --tap JingYao152/tap
  brew install --cask JingYao152/tap/auracursor

  # Upgrade from an earlier release
  brew update && brew upgrade --cask JingYao152/tap/auracursor
  ```
- **Option B — Direct Archive Download**:
  1. Quit any running older build normally via `⌘Q` (or **Quit AuraCursor** in the menu bar) so system default cursors restore cleanly.
  2. Download `AuraCursor-0.2-b2-macos.zip`, unzip it, and drag `AuraCursor.app` into `/Applications`.
  3. Clear Gatekeeper quarantine once on unnotarized beta builds if prompted:
     ```bash
     xattr -cr /Applications/AuraCursor.app
     ```
  4. Your local library, saved schemes, per-app rules, language preference, and hotkeys under `~/Library/Application Support/AuraCursor` carry over 100% intact. The Homebrew Cask template [`packaging/homebrew/auracursor.rb`](https://github.com/JingYao152/AuraCursor/blob/v0.2-b2/packaging/homebrew/auracursor.rb) has been updated to `version "0.2,2"`.

---

<a id="sha256-checksum"></a>

## 🔐 产物校验和 / Artifact Checksum (SHA-256)

> 注 / Note：以下为 `--unsigned`（Ad-hoc + Hardened Runtime）发行归档包 `AuraCursor-0.2-b2-macos.zip` 的 SHA-256（已同步写入 `packaging/homebrew/auracursor.rb` 与 `JingYao152/homebrew-tap`）。  
> SHA-256 below corresponds to the `--unsigned` (Ad-hoc + Hardened Runtime) release archive `AuraCursor-0.2-b2-macos.zip` and matches `packaging/homebrew/auracursor.rb` and `JingYao152/homebrew-tap`.

| 产物文件名 / Artifact | SHA-256 |
|---|---|
| `AuraCursor-0.2-b2-macos.zip` | `b6a3f7886c6655f1baf3a88cf8ea61689476799c8e4ea5bb99d51940f646306d` |

校验命令 / Verify after download:

```bash
shasum -a 256 -c AuraCursor-0.2-b2-macos.zip.sha256
```
