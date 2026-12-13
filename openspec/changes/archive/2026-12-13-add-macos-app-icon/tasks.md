# Tasks: 原生 macOS 应用图标资产与确定性离线生成管线（Native macOS AppIcon）

## 1. OpenSpec 规范与视觉设计
- [x] 阅读 `.stitch/DESIGN.md` 与 `app/Sources/AuraDesignTokens.swift`，确认 Precision Glass Studio 视觉语汇与 `AuraPalette` 色彩规范。
- [x] 在独立 worktree 编写 `openspec/changes/add-macos-app-icon/`（`proposal.md`、`tasks.md`、`specs/macos-app-icon/spec.md`）。

## 2. 纯 Swift + CoreGraphics 离线渲染脚本与资产生成
- [x] 编写可复现的 `scripts/generate-app-icon.swift`（仅依赖 `Foundation`、`CoreGraphics`、`ImageIO`、`UniformTypeIdentifiers`，使用显式 sRGB 色彩空间与确定性输出，支持 `--output` 参数与默认仓库路径）。
- [x] 运行脚本生成 `app/Assets.xcassets/Contents.json`、`app/Assets.xcassets/AppIcon.appiconset/Contents.json` 及 10 档标准 macOS PNG（最高 `1024x1024`），并验证重复运行输出的 SHA-256 确定性。
- [x] 通过图像读取工具目视自检大尺寸（`512x512@2x`）与小尺寸（`16x16`、`32x32`）渲染效果，确保暗色玻璃质感、Vector Violet 光晕、光标箭头轮廓与热点准星在各尺寸下清晰高对比。

## 3. XcodeGen 接入与全量构建验证
- [x] 在 `app/project.yml` 中仅挂载 `Assets.xcassets` 与 `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`（保持版本号不变），执行 `cd app && xcodegen generate`。
- [x] 设置 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`，运行 `xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build`。
- [x] 运行 `./scripts/preflight-release.sh`，确认 `dist/AuraCursor.app/Contents/Resources/` 产出 `AppIcon.icns` 与 `Assets.car`，且归档 `Info.plist` 图标键值（`CFBundleIconFile`/`CFBundleIconName`）与 `codesign --verify --deep --strict` 全部通过；随后清理未追踪的 `dist/` 产物。

## 4. 独立审查与归档收尾
- [x] 派发独立只读 Gemini Task Subagent 审查脚本确定性、Asset Catalog 规范、XcodeGen 配置与独占文件边界合规性（P0/P1/P2），修复全部有效 P0/P1 问题并复测。
- [x] 同步 `openspec/specs/macos-app-icon/spec.md`、勾选并归档 OpenSpec 变更，提交至 worktree 分支，释放 `collab_board` 租约并发布 `done` 汇报。
