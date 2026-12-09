# AuraCursor

[![CI](https://github.com/JingYao152/AuraCursor/actions/workflows/ci.yml/badge.svg)](https://github.com/JingYao152/AuraCursor/actions/workflows/ci.yml)
![macOS 15+](https://img.shields.io/badge/macOS-15%20Sequoia%2B-000000?logo=apple)
![Zero Dependencies](https://img.shields.io/badge/dependencies-0-22C55E)
![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)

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
- **懂你什么时候该换装**
  - **按应用切换**：给指定 App 单独配一套光标，或者切到写代码/修图软件时自动临时恢复系统默认。
  - **浅深色模式联动**：macOS 切暗黑模式时，光标也跟着自动换上深色方案。
  - **零权限全局快捷键 & 菜单栏速切**：随时按 `⌘⌥⇧S` 轮换保存好的方案，或者在菜单栏一键切回上一套；万一在全屏游戏/演示里翻车，按 `⌘⌥⇧R` 一秒还原系统默认指针。这两组快捷键都支持在应用内自定义录制（依然零辅助功能 / 输入监控权限）。

---

## 🚀 怎么上手使用

### 1. 获取应用
目前处于 **Public Beta** 阶段，你可以直接从 [GitHub Releases (`v0.1-b1`)](https://github.com/JingYao152/AuraCursor/releases/tag/v0.1-b1) 下载无签名测试包，或者拉代码本地编译（见下方）；后续正式版还会接入公证与 **Homebrew Cask** 分发（模板已准备好：[`packaging/homebrew/auracursor.rb`](packaging/homebrew/auracursor.rb)）。

> **系统要求**：macOS 15.0 Sequoia 及以上（Apple Silicon 已实机验证；因使用私有 CoreGraphics 接口，不上架 Mac App Store）。如直接运行未公证的 Beta 包被 Gatekeeper 拦截，解压拖入 `/Applications` 后执行一次 `xattr -cr /Applications/AuraCursor.app` 即可。

### 2. 三步换上新光标
1. **导入素材**：打开 AuraCursor，把下载好的 `.zip` / 文件夹 / `.cur` / `.ani` / `.cape` / Xcursor / PNG / GIF / SVG 直接拖进窗口；或者直接点一键导入内置的浅/深色入门包。
2. **试手感 & 微调**：在右侧 Playground 区域晃晃鼠标试试效果，觉得点击落点偏了就进校准页微调热点，顺手也可以调个染色、加点柔光阴影或改改动画速度。
3. **应用到系统**：点“应用”即可全局生效！平时把主窗口关掉也没关系，菜单栏常驻着快捷入口，随时切方案、调缩放、开左手镜像或一键还原。

### 3. 放心折腾的底线（安全与兜底）
- **完全本地离线**：零网络请求，你的素材和配置只待在本地 `~/Library/Application Support/AuraCursor`。
- **零 TCC 隐私弹窗**：不需要“辅助功能”、不需要“输入监控”、不需要“完全磁盘访问”，也不要求关闭 SIP 或 `sudo`。
- **怎么退出都不怕留烂摊子**：正常退出（`⌘Q`）自动还原系统默认光标；就算不小心崩溃或被 `kill -9`，下次启动也会第一时间帮你恢复默认，不会把屏幕卡在坏光标上；休眠唤醒和外接显示器拔插也有自动校验兜底。
- 需要反馈 Bug 时，可以在工具栏或菜单栏导出**脱敏诊断包（JSON）**，已自动剥离用户名和本机绝对路径。

---

## 🛠️ 本地开发、测试与打包

需要 **Xcode 16+** 与 [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）：

```bash
# 1. 跑核心解析、安全与脱敏日志单元测试（100+ 用例）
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

# 使用 Developer ID 签名并提交 Apple 公证
DEVELOPER_ID_APP="Developer ID Application: Your Name (TEAMID)" \
APPLE_TEAM_ID="TEAMID" \
NOTARY_PROFILE="auracursor-notary" \
./scripts/release.sh
```

脚本会在 `dist/` 下产出 `AuraCursor-<VERSION>-b<BUILD>-macos.zip` 与 `.sha256`，并顺便打印好可直接粘贴进 [`packaging/homebrew/auracursor.rb`](packaging/homebrew/auracursor.rb) 的 `version` / `sha256` 片段。完整的人工实机验收步骤见 [`docs/release-checklist.md`](docs/release-checklist.md)。

---

## 🤝 参与贡献 & 开源协议

欢迎提 Issue 反馈野生指针包兼容问题（顺手附上脱敏诊断包更好定位），也欢迎提交 PR！

本项目基于 [GNU General Public License v3.0](LICENSE) 开源。
