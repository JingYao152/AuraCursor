# AuraCursor

一个免费开源（GPL-3.0）、零第三方依赖、完全本地离线的 macOS 15+ 原生系统级光标工坊：将 Windows 指针包、macOS `.cape`、Linux Xcursor 主题以及 PNG / GIF / SVG 矢量素材直接转化为热点准确、视觉清晰、可随时恢复的 macOS 系统光标。

## 核心能力（Public Beta）

- **全格式零依赖拖拽导入与方案互通**：
  - 原生纯 Swift 解析 Windows `.cur`、`.ani`（RIFF 动画帧/延迟/序列）、含 `Install.inf` 文件夹（UTF-8 / UTF-16LE / GB18030，不执行脚本）与 `.zip` 压缩包（含 Zip Slip / 符号链接 / 加密 / 嵌套 / Zip Bomb 防护）。
  - 支持 macOS `.cape` 方案导入与导出、Linux Xcursor 主题导入、PNG / GIF 图片与动图转光标，以及 `.svg` 矢量多倍率（1x / 2x / 3x）原生渲染。
  - 内置完全离线的浅色 / 深色双主题 SVG 矢量入门包，支持一键导入体验。
- **13 个系统角色替换与实时重绑定**：
  - 覆盖箭头、文本光标（IBeam）、手型（Hand）、十字准星、各类缩放双向箭头与禁用/忙碌等 13 个可应用系统角色，支持单角色应用/恢复、整包一键应用以及在本地库中交互式重绑定光标角色。
- **精准校准与非破坏性本地视觉工坊**：
  - **十字准星热点校准与 Live Cursor Playground**：可视化网格准星、方向键 `1px` / `Shift+方向键 10px` 微调、点击靶心实测、恢复默认热点，持久化在本地库且绝不修改源文件。
  - **视觉效果与动画控制**：纯 CoreGraphics 非破坏性色调染色与柔光阴影、左手镜像模式、动画光标播放调速（`.ani` / 多帧 GIF / 动画 Xcursor，`0.5×–2.0×`）与实时预览，并支持同步导出至 `.cape`。
- **智能场景切换与零 TCC 全局热键**：
  - **按应用光标规则（Per-App Rules）**：按前台应用 Bundle ID 自动切换指定光标方案或临时恢复系统默认。
  - **浅深色外观联动与辅助功能冲突提示**：跟随 macOS 浅色 / 深色模式自动切换绑定方案，自动检测系统“指针轮廓/填充颜色”冲突并给出引导。
  - **零 TCC 全局热键与菜单栏速切**：基于 Carbon `RegisterEventHotKey` 提供 `⌘⌥⇧R`（紧急恢复全部系统光标）与 `⌘⌥⇧S`（循环切换已保存方案），常驻菜单栏支持一键切回上一套方案、切换镜像/缩放与快速恢复。
- **全生命周期兜底与隐私红线**：
  - 退出即恢复、“恢复并移除”彻底重置、基于 `SMAppService` 的零 TCC 登录自启；休眠唤醒与外接显示器变更自动校验重应用；异常崩溃强退后下次启动自动恢复系统默认且不静默重应用。
  - **完全本地离线**：零网络请求、不修改源文件、零辅助功能 / 输入监控 / 完全磁盘访问权限弹窗、不关闭 SIP、无需 root；支持主动导出脱敏 JSON 诊断包。

## 系统要求与分发方式

- **最低系统**：macOS 15.0 Sequoia 及以上（已在 macOS 15 Apple Silicon 验证；macOS 26+ 自动探测 `ArrowS` / `IBeamS` 键名并在未验证环境提示）。
- **分发方式**：GitHub Releases 与 Homebrew Cask（模板见 [`packaging/homebrew/auracursor.rb`](packaging/homebrew/auracursor.rb)；因使用私有 CoreGraphics 接口，不上架 Mac App Store）。

## 本地开发与验证

需要 Xcode 16+ 与 [XcodeGen](https://github.com/yonaskolb/XcodeGen)：

```bash
# 1. 运行核心解析、安全与诊断日志单元测试
cd spike
swift test --disable-sandbox

# 2. 生成并构建 macOS 应用（Debug）
cd ../app
xcodegen generate
xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build
```

### 发布前离线预检与 CI 门禁

- **本地一键预检**（离线执行单测、零网络/零 TCC 静态红线扫描、版本与 Cask 校验、Debug 构建、`--unsigned` Release 签名与 Hardened Runtime / SHA-256 核验）：
  ```bash
  # 完整模式
  ./scripts/preflight-release.sh

  # 快速模式（仅单测 + 静态红线 + 元数据/Cask/文档校验）
  ./scripts/preflight-release.sh --quick
  ```
- **持续集成**：每次向 `main` 推送或提交 Pull Request 时，[`.github/workflows/ci.yml`](.github/workflows/ci.yml) 会在 `macos-15` runner 上自动运行上述测试、构建与 `--unsigned` Release 签名校验。

## Release 打包、公证与 Homebrew Cask

```bash
# 本地验证 Release 构建（无 Developer ID 证书，可选 --skip-tests 跳过重复单测）
./scripts/release.sh --unsigned

# 使用 Developer ID 证书签名并提交 Apple 公证
DEVELOPER_ID_APP="Developer ID Application: Your Name (TEAMID)" \
APPLE_TEAM_ID="TEAMID" \
NOTARY_PROFILE="auracursor-notary" \
./scripts/release.sh
```

打包完成后，脚本会生成 `dist/AuraCursor-<VERSION>-b<BUILD>-macos.zip` 及其 `.sha256` 校验文件，并直接输出可直接复制到 [`packaging/homebrew/auracursor.rb`](packaging/homebrew/auracursor.rb) 的 `version` 与 `sha256` 更新片段（Release Tag 约定为 `v<VERSION>-b<BUILD>`）。

完整发布前验收清单见 [`docs/release-checklist.md`](docs/release-checklist.md)。

## 开源协议

本项目基于 [GNU General Public License v3.0](LICENSE) 发布。
