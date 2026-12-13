# Proposal: 原生 macOS 应用图标资产与确定性离线生成管线（Native macOS AppIcon）

## Background
当前 AuraCursor（macOS 15+ 原生光标定制工具）在 `app/project.yml` 中尚未接入 `Assets.xcassets` 与 `AppIcon.appiconset`，导致在 Finder、Dock、Spotlight 及 Release 归档产物 `AuraCursor.app` 中仅显示系统默认占位图标，与 `.stitch/DESIGN.md` 定义的「AuraCursor Precision Glass Studio」视觉识别体系存在明显断层。

## Goals
1. **建立纯 Swift + CoreGraphics 确定性离线生成脚本（`scripts/generate-app-icon.swift`）**：零第三方依赖、零网络请求、零 TCC 权限、不依赖 GUI 窗口服务（无 `AppKit` 依赖），基于固定 sRGB 色彩空间与有序 JSON 序列化，可 100% 字节级复现输出全套 macOS `AppIcon` 资产。
2. **契合 Precision Glass Studio 视觉语言与小尺寸清晰度**：遵循 macOS HIG squircle 网格比例，融合暗色玻璃圆角底座（Obsidian Slate / Graphite Frosted）、柔光渐变高光边框、Vector Violet (`#8B5CF6`) 与 Optical Cobalt (`#2F7CF6`) 双色光晕、立体高对比光标箭头与热点十字准星；在 `16pt`/`32pt` 小尺寸下执行光学简化与对比度增强，确保小图标轮廓锐利可辨。
3. **接入原生 Asset Catalog 与 XcodeGen 构建验证**：产出符合 Apple 规范的 `app/Assets.xcassets/Contents.json`、`app/Assets.xcassets/AppIcon.appiconset/Contents.json` 及全部 10 档标准 macOS PNG（`16x16`、`32x32`、`128x128`、`256x256`、`512x512` 的 `1x`/`2x`，最高 `1024x1024`），通过 `app/project.yml` 挂载并由 `xcodegen generate`、`xcodebuild Debug` 与 `./scripts/preflight-release.sh` 全量验证 `AppIcon.icns`、`Assets.car`、`Info.plist` 图标键值及严格代码签名。

## Non-Goals
- 不修改 `MARKETING_VERSION`、`CURRENT_PROJECT_VERSION`、`app/Info.plist`、`app/Sources/*.swift`、`spike/**`、`scripts/preflight-release.sh`、`scripts/release.sh`、`packaging/**`、`README.md` 或 `docs/**`。
- 不引入任何外部设计工具链、在线拉取资源或第三方图像依赖库。
- 不在本变更中改动菜单栏状态图标（`MenuBarExtra` 仍沿用现有系统符号）。
