# AuraCursor

[![CI](https://github.com/JingYao152/AuraCursor/actions/workflows/ci.yml/badge.svg)](https://github.com/JingYao152/AuraCursor/actions/workflows/ci.yml)
![macOS 15+](https://img.shields.io/badge/macOS-15%20Sequoia%2B-000000?logo=apple)
![Zero Dependencies](https://img.shields.io/badge/dependencies-0-22C55E)
![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)

**简体中文** | [English](README.en.md)

**给 macOS 换一套好看的鼠标指针，本来就不该那么折腾。**

网上有大把精致的 Windows 动态指针包（`.cur` / `.ani`）、macOS `.cape`、Linux Xcursor 主题，甚至随便一张喜欢的像素 PNG 或动图 GIF——但在 Mac 上想把它们变成系统级光标，往往要么得装闭源付费软件，要么被弹窗追着要“辅助功能 / 输入监控”权限，甚至还得关 SIP。

**AuraCursor** 是用纯 SwiftUI + AppKit + CoreGraphics 写的原生 macOS 15+ 光标小工坊：**零第三方依赖、完全离线不联网、不弹任何隐私权限、不关 SIP、不改原文件**，把喜欢的指针包直接拖进来就能用，不想用了按一下快捷键就能一秒恢复原样。

---

## ✨ 你能拿它玩什么

- **什么格式都能直接拖进来**
  - Windows 指针：`.cur`、`.ani` 动态光标、带 `Install.inf` 的整个文件夹（UTF-8 / UTF-16LE / GB18030 自动识别，只解析不执行脚本），以及 `.zip` 压缩包（内置 Zip Slip / 软链 / 加密包 / 炸弹包防护）。
  - 跨平台与图片素材：macOS `.cape` 导入与导出、Linux Xcursor 主题导入、PNG / GIF 转静态或动态光标，以及 `.svg` 矢量图按 1x / 2x / 3x 原生高清渲染。
  - 手头暂时没素材？App 里自带了一套完全离线的**浅色 / 深色矢量入门包**，点一下就能先玩起来。
- **13 种系统光标状态，想换哪个换哪个**
  - 覆盖默认箭头、文本 IBeam、小手、十字准星、各方向缩放、忙碌/禁用等 13 个 macOS 系统角色。既可以整包一键套用，也可以单个替换、自由重新绑定角色。
- **点歪了？自己用十字准星调到严丝合缝**
  - 内置 **Live Cursor Playground** 和可视化网格准星：直接用方向键 `1px`（按住 `Shift` 为 `10px`）微调点击热点，现场点靶心试手感，调完只存在本地库，绝不动你的原始文件。
- **不用打开 PS，本地直接二创**
  - 基于纯 CoreGraphics 的非破坏性**染色 & 柔光阴影**、**左手镜像模式**，以及动态光标播放**调速（`0.5×–2.0×`，支持 `.ani` / 多帧 GIF / 动画 Xcursor）**，改完还可以直接导出成 `.cape` 分享给朋友。
  - 内置 **6 套离线视觉风格预设**（还原原色、赛博青光、暖琥珀、护眼高对比黄、矢量柔光紫、曜石投影）点选即改当前光标；还支持通过**批量应用**将当前染色与阴影效果一次性原子套用到**整套指针包**（组内 ≥2 项）或**全部已应用系统角色**，同时自动隔离正在生效的按应用规则、末尾单次刷新防闪烁，并支持一键批量还原原色与**单步原子撤销**（全程绝不改动原始文件）。
- **懂你什么时候该换装**
  - **按应用切换 & 方案绑定**：给指定 App 单独配回退系统默认、切换单个光标、切换整套指针包，或**直接绑定一套已保存光标方案**；切入即生效，离开应用或删除目标方案时自动无损还原基线。规则弹窗内置**实时搜索**（支持按应用名、Bundle ID、已绑定方案名或预设分类过滤），并在后台浅层扫描 `/Applications`、`~/Applications`、`/System/Applications`（最多 2 层、不进入 `.app/Contents/`）自动列出本机已安装应用，全程零额外权限、零联网。
  - **浅深色模式联动 & 中英双语免重启切换**：macOS 切暗黑模式时光标自动跟随换上深色方案；工具栏与菜单栏均支持在**跟随系统 / 简体中文 / English** 之间一键实时切换界面与诊断提示语言，无需重启应用。
  - **零权限全局快捷键、方案直达与菜单栏速切**：随时按 `⌘⌥⇧S` 轮换保存好的方案，或在菜单栏一键切回上一套；万一在全屏游戏/演示里翻车，按 `⌘⌥⇧R` 一秒还原系统默认指针。除了这两条系统热键可在应用内自定义录制外，还能为任意**已保存方案单独绑定直达全局快捷键**（如 `⌘⌥1`），内置**双向冲突保护**（系统热键与各方案热键两两互斥、系统占用时自动回滚原绑定，且“恢复默认系统热键”会保留不冲突的方案绑定），全程基于 Carbon `RegisterEventHotKey` 与窗口内局部按键捕获，依然零辅助功能 / 输入监控权限。

---

## 🚀 怎么上手使用

### 1. 获取应用
目前处于 **Public Beta** 阶段，你可以通过以下任一方式安装：

- **Homebrew Tap（推荐）**：
  ```bash
  brew tap JingYao152/tap
  brew trust --tap JingYao152/tap
  brew install --cask JingYao152/tap/auracursor
  ```
- **直接下载预编译包**：从 [GitHub Releases (`v0.2-b2`)](https://github.com/JingYao152/AuraCursor/releases/tag/v0.2-b2) 下载测试包（本版双语更新日志见 [`docs/release-notes-v0.2-b2.md`](docs/release-notes-v0.2-b2.md)，Cask 同步模板见 [`packaging/homebrew/auracursor.rb`](packaging/homebrew/auracursor.rb)），或者拉代码本地编译（见下方）。

> **系统要求**：macOS 15.0 Sequoia 及以上（Apple Silicon 已实机验证；因使用私有 CoreGraphics 接口，不上架 Mac App Store）。当前未公证的 Beta 包如首次启动被 Gatekeeper 拦截，解压拖入 `/Applications`（或经 Homebrew 安装）后执行一次 `xattr -cr /Applications/AuraCursor.app` 即可。

### 2. 三步换上新光标
1. **导入素材**：打开 AuraCursor，把下载好的 `.zip` / 文件夹 / `.cur` / `.ani` / `.cape` / Xcursor / PNG / GIF / SVG 直接拖进窗口；或者直接点一键导入内置的浅/深色入门包。
2. **试手感 & 微调**：在右侧 Playground 区域晃晃鼠标试试效果，觉得点击落点偏了就进校准页微调热点，顺手也可以调个染色、加点柔光阴影或改改动画速度。
3. **应用到系统**：点“应用”即可全局生效！平时把主窗口关掉也没关系，菜单栏常驻着快捷入口，随时切方案、调缩放、开左手镜像或一键还原。

### 3. 放心折腾的底线（安全与兜底）
- **完全本地离线**：应用本体零网络请求，你的素材和配置只待在本地 `~/Library/Application Support/AuraCursor`；如需查看新版本，仅在你手动点击菜单中的“检查更新（当前 v0.2-b2）…”时调用系统浏览器打开 GitHub Releases（或执行 `brew upgrade --cask JingYao152/tap/auracursor`）。
- **零 TCC 隐私弹窗**：不需要“辅助功能”、不需要“输入监控”、不需要“完全磁盘访问”，也不要求关闭 SIP 或 `sudo`。
- **怎么退出都不怕留烂摊子**：正常退出（`⌘Q`）自动还原系统默认光标；就算不小心崩溃或被 `kill -9`，下次启动也会第一时间帮你恢复默认，不会把屏幕卡在坏光标上；休眠唤醒和外接显示器拔插也有自动校验兜底。
- 需要反馈 Bug 时，可以在工具栏或菜单栏导出**脱敏诊断包（JSON）**，已自动剥离用户名和本机绝对路径。

### 4. 常见问题：录屏、截图与远程桌面表现
- **静态自定义光标（`.cur` / 单帧 PNG / SVG）**：在 macOS 15 实测中，系统截图（如 `screencapture -C`）可以正常捕获自定义静态光标；若在部分应用内部画布看到应用自带的十字/画笔等指针（如“预览”图片区），属于应用主动覆盖系统指针的正常行为。
- **多帧动画光标（`.ani` / 动态 GIF / 动画 Xcursor）在系统录屏与截图下的已知限制**：macOS 底层通过 CoreGraphics 垂直多帧图集（sprite strip）注册动画光标，系统自带截图可能会把整条垂直序列图画出来，QuickTime Player 等系统录屏也存在已知的光标画面异常/损坏问题（macOS 平台已知缺陷，详见 [`docs/spike-cgs-result.md`](docs/spike-cgs-result.md) 第 2.8 节说明及 [Mousecape #204](https://github.com/alexzielenski/Mousecape/issues/204)；注：QuickTime 录屏未在本机 Spike 中单独实测）；另外，本机实测表明部分远程桌面软件在传输画面时不会渲染光标动画，只会停留在第 0 帧（与系统自带等待光标表现一致）。
- **实用排查与规避建议**：
  1. **录屏或截图前快速切换**：用你绑定的**方案直达快捷键**、`⌘⌥⇧S` 或菜单栏先切到一套**静态光标方案**，或者直接按 `⌘⌥⇧R` 临时还原系统默认光标，录完再一键切回；
  2. **给录屏软件配按应用规则**：如果你经常使用 QuickTime Player、OBS 等工具录屏，可以在**按应用规则**里搜索并添加该应用，设为“自动回退系统默认”或“切换为已保存方案”（并选择一套静态方案），切到录屏软件时自动切换、离开后自动恢复；
  3. **确认动画是否真实生效**：验证动态光标的实际播放效果请在物理显示器上直接观察，不要以系统截图或远程桌面画面静止作为判断依据。

---

## 🛠️ 本地开发、测试与打包

需要 **Xcode 16+** 与 [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）：

```bash
# 1. 跑核心解析、双语国际化、安全与脱敏日志单元测试（130 项用例）
cd spike
swift test --disable-sandbox

# 2. 生成 Xcode 工程并构建 Debug 版
cd ../app
xcodegen generate
xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build
```

### 一键预检 & CI 门禁
每次发版前，本地可以离线跑一遍预检脚本（包含单测、零联网/零 TCC 静态红线扫描、版本号与 Cask 模板校验、Debug 构建以及 `--unsigned` Release 签名 / Hardened Runtime / SHA-256 校验）：

```bash
# 完整发布前预检
./scripts/preflight-release.sh

# 快速预检（单测 + 静态红线 + 元数据/Cask/文档检查）
./scripts/preflight-release.sh --quick
```

每次推送或提交 PR 到 `main`，[`.github/workflows/ci.yml`](.github/workflows/ci.yml) 也会在 `macos-15` 上自动跑一遍同样的门禁检查。

### Release 打包与公证
```bash
# 本地验证 Release 归档（无需 Developer ID 证书）
./scripts/release.sh --unsigned

# 只读检查本机 Developer ID 证书与公证 Profile 指引
./scripts/setup-notary-profile.sh --check --profile auracursor-notary

# 使用 Developer ID 签名并提交 Apple 公证（支持 API Key / 钥匙串 Profile / CI 兜底三路路由）
DEVELOPER_ID_APP="Developer ID Application: Your Name (TEAMID)" \
APPLE_TEAM_ID="TEAMID" \
NOTARY_PROFILE="auracursor-notary" \
./scripts/release.sh --require-notarization
```

脚本会在 `dist/` 下产出 `AuraCursor-<VERSION>-b<BUILD>-macos.zip`、`.sha256` 与 `release-metadata.json`，并打印可直接粘贴进 [`packaging/homebrew/auracursor.rb`](packaging/homebrew/auracursor.rb) 的 `version` / `sha256` 片段。完整的 Developer ID 证书导出、App Store Connect API Key、GitHub Actions Secrets（[`.github/workflows/release.yml`](.github/workflows/release.yml)）与 Homebrew Tap 跨仓联动配置指南见 [`docs/signing-and-notarization.md`](docs/signing-and-notarization.md)；完整的人工实机验收步骤见 [`docs/release-checklist.md`](docs/release-checklist.md)。

---

## 🤝 参与贡献 & 开源协议

欢迎提 Issue 反馈野生指针包兼容问题（顺手附上脱敏诊断包更好定位），也欢迎提交 PR！

本项目基于 [GNU General Public License v3.0](LICENSE) 开源。
