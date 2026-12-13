## Purpose

为 AuraCursor 建立可离线复现的原生 macOS `AppIcon` 资产生成脚本与 Xcode Asset Catalog 集成规范，使应用在 Dock、Finder、Spotlight 与 Release 分发包中呈现符合「Precision Glass Studio」设计语言的原生图标。

## Requirements

### Requirement: 确定性离线 Swift + CoreGraphics 图标生成脚本
仓库 MUST 提供独立可执行的 `scripts/generate-app-icon.swift` 脚本，该脚本 SHALL 仅依赖 macOS 系统框架（`Foundation`、`CoreGraphics`、`ImageIO`、`UniformTypeIdentifiers`），不得引入第三方依赖、网络请求或 TCC 敏感权限 API。脚本 MUST 使用显式 sRGB 色彩空间与确定性编码策略，重复运行产出字节完全一致的 PNG 与有序 JSON 资产，且支持默认输出至仓库 `app/Assets.xcassets` 以及通过 `--output <dir>` 指定自定义输出目录。

#### Scenario: 重复离线运行输出完全一致的图标资产
- **WHEN** 开发者在离线环境下连续两次执行 `swift scripts/generate-app-icon.swift --output <tmp-dir>`
- **THEN** 两次生成的全部 10 个 PNG 文件及 `Contents.json` 的 SHA-256 校验值完全一致，且脚本退出码为 `0`

### Requirement: Precision Glass Studio 视觉一致性与全尺寸清晰度
生成的 `AppIcon` MUST 遵循 macOS HIG squircle 图标网格比例，视觉元素 SHALL 包含深邃暗色玻璃圆角底座、柔光渐变高光边框、Vector Violet (`#8B5CF6`) 光晕（辅以 Optical Cobalt `#2F7CF6` 纵深光效）、高对比度立体光标箭头以及位于光标尖端的热点十字准星。针对 `16pt` 与 `32pt` 小尺寸槽位，渲染器 MUST 按逻辑点数执行光学简化与对比度增强，避免细密网格糊化并确保小尺寸轮廓清晰可辨。

#### Scenario: 检查标准全尺寸 macOS 图标集完整性与小尺寸可读性
- **WHEN** 脚本生成 `app/Assets.xcassets/AppIcon.appiconset/`
- **THEN** 目录内包含 `16x16`、`32x32`、`128x128`、`256x256`、`512x512` 对应的 `1x` 与 `2x` 共 10 个 PNG（像素尺寸覆盖 `16×16` 至 `1024×1024`），且与 `Contents.json` 中的 `size`、`scale`、`idiom: "mac"`、`filename` 一一对应

### Requirement: 原生 XcodeGen 挂载与 Release 归档图标验证
`app/project.yml` MUST 挂载 `Assets.xcassets` 并声明 `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`，同时不得改动 `MARKETING_VERSION`、`CURRENT_PROJECT_VERSION` 或违反离线/零 TCC 红线。经 `xcodegen generate` 与 Release 归档构建后，产出的 `AuraCursor.app` MUST 在 `Contents/Resources/` 中包含编译后的 `AppIcon.icns` 与 `Assets.car`，其展开后的 `Contents/Info.plist` MUST 包含指向 `AppIcon` 的图标键值（`CFBundleIconFile`、`CFBundleIconName`），且通过 `codesign --verify --deep --strict` 校验。

#### Scenario: 执行完整 Preflight 与 Release 归档校验
- **WHEN** 在设置 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` 后运行 `cd app && xcodegen generate`、`xcodebuild` Debug 构建与 `./scripts/preflight-release.sh`
- **THEN** Debug 构建与完整 Preflight 均全部通过，`dist/AuraCursor.app/Contents/Resources/` 中同时存在非空的 `AppIcon.icns` 与 `Assets.car`，`dist/AuraCursor.app/Contents/Info.plist` 自动合并图标键值且严格签名校验通过
