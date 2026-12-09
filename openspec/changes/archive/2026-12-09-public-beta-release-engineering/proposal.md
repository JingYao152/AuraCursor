## Why

AuraCursor 的核心功能、Stitch 前端重塑与 Track A/B 加固均已完成（29 项 OpenSpec 规范已归档），但面向 Public Beta 对外交付的发布工程化与文档明显滞后：
- 仓库尚无自动化 CI 工作流，缺乏合入与发版前的自动化测试、XcodeGen 与 Hardened Runtime 构建门禁；
- `docs/release-checklist.md` 缺少离线可复用的自动化 preflight 校验脚本，人工核对易遗漏版本一致性、零网络/零 TCC 静态红线与签名校验；
- `README.md` 宣称支持 Homebrew 分发但尚无 Homebrew Cask 模板，且文档内容仍停留在早期“仅支持核心三角色（其余 14 角色 v1.1 支持）”的过时描述。

## What Changes

- 新增 `.github/workflows/ci.yml`：在 `macos-15` runner 上配置并发取消与 `HOMEBREW_NO_AUTO_UPDATE=1`，自动执行 `swift test --disable-sandbox`、`xcodegen generate`、Debug 构建以及 `./scripts/release.sh --unsigned --skip-tests`，并精确校验产物 Hardened Runtime 标志、`codesign --verify --deep --strict` 与 `.zip.sha256`。
- 新增 `scripts/preflight-release.sh`（支持默认完整模式与 `--quick` 快速模式）：离线一键执行 Public Beta 发布前自动化预检，包括单元测试、三类统一静态红线检查（网络 API / TCC API / 权限声明，跳过纯注释行并覆盖 `app/project.yml`）、两段式版本校验（源码占位符 + 打包后 `Info.plist` 展开值比对）、Homebrew Cask 语法与一致性校验、文档过时词校验，以及完整模式下的 Debug 构建与 `--unsigned` Release 签名/SHA-256 校验。
- 新增 `packaging/homebrew/auracursor.rb`：标准化 Homebrew Cask 模板（采用 `version "0.1,1"` 与 `v#{version.csv.first}-b#{version.csv.second}` Tag 约定，`depends_on macos: ">= :sequoia"`，`uninstall quit: "com.auracursor.app"` 与完整 `zap trash` 清单），并更新 `scripts/release.sh` 支持 `--skip-tests` 及在打包后打印可直接复制的 `version` / `sha256` Cask 更新片段。
- 全面对齐 `README.md` 与 `docs/release-checklist.md`：移除过时的“核心三角色 / v1.1”表述，完整反映 13 角色实时重绑定、多格式导入导出（`.cur`/`.ani`/文件夹+`Install.inf`/`.zip`/`.cape`/Xcursor/PNG/GIF/SVG）、左手镜像、按应用规则、浅深外观联动、ANI 调速、CoreGraphics 非破坏性染色/柔光阴影、离线双主题入门包、零 TCC 全局热键与菜单栏速切，并补齐 CI、preflight 脚本与 Homebrew Cask 使用说明。

## Non-goals

- 不改动任何 Swift 业务代码（`app/Sources/`、`spike/Sources/`）、`Codable` 持久化模型或 UI 组件（保持产品行为零回归）。
- 不配置外部公证密钥或自动发布到 GitHub Releases / Homebrew Tap（仅提供可验证的 CI 流程、本地签名/公证脚本与 Cask 模板）。

## Capabilities

### New Capabilities
- `public-beta-release-engineering`: AuraCursor Public Beta 自动化 CI 门禁、离线 preflight 校验脚本、Homebrew Cask 模板与对外文档同步机制。

### Modified Capabilities
- 无

## Impact

- `.github/workflows/ci.yml`（新增）
- `scripts/preflight-release.sh`（新增）
- `scripts/release.sh`（新增 `--skip-tests` 参数与 Release 结束后的 Cask 更新片段输出）
- `packaging/homebrew/auracursor.rb`（新增）
- `README.md`（对齐已实现能力与发布流程）
- `docs/release-checklist.md`（补充 preflight 脚本、CI 与 Homebrew Cask 核对项，清理过时三角色表述）
