# AuraCursor

一个免费开源（GPL-3.0）、零第三方依赖的 macOS 15+ 原生系统级光标工具：把 Windows 指针包（`.cur` / `.ani` / 含 `Install.inf` 文件夹 / `.zip`）直接变成 macOS 上可用、热点准确、可随时恢复的系统光标。

## 核心能力（Public Beta）

- **四种 Windows 指针包零依赖拖拽导入**：原生纯 Swift 解析 `.cur`、`.ani`（RIFF 动画帧/延迟/序列）、含 `Install.inf` 文件夹（UTF-8 / UTF-16LE / GB18030，不执行脚本）与 `.zip` 压缩包（含 Zip Slip / 符号链接 / 加密 / 嵌套 / Zip Bomb 防护）。
- **核心三角色系统替换**：支持将指针包中的**系统箭头（Normal Select）**、**文本光标（Text Select / IBeam）**与**手型光标（Hand / Link）**应用为系统级光标，支持单角色应用/恢复与整包核心角色一键应用；其余 14 个角色保存在本地库中供预览与校准（v1.1 支持应用）。
- **十字准星热点校准与 Live Cursor Playground**：可视化网格准星、方向键 `1px` / `Shift+方向键 10px` 微调、点击靶心实测、恢复默认热点，按本地库条目持久化且不修改原始文件。
- **全生命周期兜底与隐私承诺**：
  - 常驻菜单栏一键恢复（单角色 / 全部恢复）、退出即恢复、“恢复并移除”彻底重置。
  - 基于 `SMAppService` 的零 TCC 登录自启；休眠唤醒与显示器变更自动校验重应用；崩溃强退后下次启动自动恢复默认且不静默重应用。
  - **完全本地离线**：默认零网络请求、不修改源文件、零辅助功能/输入监控权限、不关闭 SIP、无需 root。
  - **本地脱敏诊断日志**：支持用户主动导出脱敏 JSON 诊断包以便反馈 Issue。

## 系统要求与支持矩阵

- **最低系统**：macOS 15.0+（已在 macOS 15 Apple Silicon 验证；macOS 26+ 自动探测 `ArrowS` / `IBeamS` 键名并在未验证环境提示）。
- **分发方式**：GitHub Releases / Homebrew（因使用私有 CoreGraphics 接口，不上架 Mac App Store）。

## 本地开发与构建

需要 Xcode 16+ 与 [XcodeGen](https://github.com/yonaskolb/XcodeGen)：

```bash
# 1. 运行核心解析、安全与诊断日志单元测试
cd spike
swift test

# 2. 生成并构建 macOS 应用（Debug）
cd ../app
xcodegen generate
xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build
```

## Release 打包与公证

```bash
# 本地验证 Release 构建（无 Developer ID 证书）
./scripts/release.sh --unsigned

# 使用 Developer ID 证书签名并提交 Apple 公证
DEVELOPER_ID_APP="Developer ID Application: Your Name (TEAMID)" \
APPLE_TEAM_ID="TEAMID" \
NOTARY_PROFILE="auracursor-notary" \
./scripts/release.sh
```

完整发布前验收清单见 [`docs/release-checklist.md`](docs/release-checklist.md)。

## 开源协议

本项目基于 [GNU General Public License v3.0](LICENSE) 发布。
