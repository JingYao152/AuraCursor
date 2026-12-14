## Why

AuraCursor 已完成 Public Beta `v0.1-b2` 发布（全 9 种输入格式回归、离线双主题入门包、13 角色替换与重绑定、Live Cursor Playground 与热点校准、6 套离线视觉预设与原子批量调色/单步撤销、按应用绑定已保存方案与零权限本地应用搜索、零 TCC 全局与方案直达热键、原生 `AppIcon` 与全绿 macOS-15 CI），但目前仓库首页仅有中文 `README.md`，海外 macOS 用户与开源开发者难以直接了解产品定位、安装/解除未公证包隔离步骤、安全底线、录屏已知限制及本地构建与打包流程；同时 `scripts/preflight-release.sh` 第 5 步尚未将英文首页纳入文档一致性与双向互链校验，存在后续发版时中英文文档脱节的风险。

## What Changes

- 新增地道、亲切且与当前 `v0.1-b2` 能力 100% 对齐的英文首页 `README.en.md`，覆盖 9 种输入格式、离线浅/深色入门包、13 个系统光标角色、Live Cursor Playground 与像素级热点校准、6 套离线视觉风格预设与原子批量调色/单步撤销、左手镜像与动画调速、按应用规则绑定已保存方案与零权限本地应用搜索、浅深色模式联动、零 TCC 全局与方案直达热键及菜单栏速切、`v0.1-b2` 下载与 `xattr -cr` 指引、安全底线与崩溃/休眠/显示器兜底、录屏/截图 sprite strip 已知限制与规避建议，以及完整的本地开发、预检、CI、公证打包与 Homebrew Cask 指引。
- 在 `README.md` 与 `README.en.md` 顶部徽章下方分别加入双向语言切换入口（中文页 `**简体中文** | [English](README.en.md)`，英文页 `[简体中文](README.md) | **English**`）。
- 扩展 `scripts/preflight-release.sh` 第 5 步文档一致性门禁：
  - 将 `README.en.md` 纳入文件存在性与可读性检查、中英文过时词禁令（`核心三角色`、`core three/3 roles`、`three core roles` 与带数字边界的 `[vV]1.1`）与三处必需工程路径（`scripts/preflight-release.sh`、`.github/workflows/ci.yml`、`packaging/homebrew/auracursor.rb`）校验；
  - 新增中英文 README 顶部（前 20 行）完整双向语言切换条整行校验（`README.md` 含 `**简体中文** | [English](README.en.md)`，`README.en.md` 含 `[简体中文](README.md) | **English**`）。
- 通过 OpenSpec Delta Spec 同步更新 `public-beta-release-engineering` 规格，在归档阶段自动合入 `openspec/specs/public-beta-release-engineering/spec.md`。

## Non-goals

- 不修改任何 Swift 源码、测试源码、Xcode 工程配置、Cask 模板或 `docs/` 下既有文档（严守独占路径边界：`app/**`、`spike/**`、`docs/**`、`packaging/**` 保持只读）。
- 不做应用内 UI 本地化（`.xcstrings` / `Localizable`），仅聚焦仓库英文主页 `README.en.md`、中英文互链与发布前文档预检门禁。
- 不触发发版、不改动版本号或 SHA-256，也不直接合并回 `main`。

## Capabilities

### New Capabilities
- 无

### Modified Capabilities
- `public-beta-release-engineering`: 将 `README.en.md` 纳入 Public Beta 文档对齐要求与 `scripts/preflight-release.sh` 第 5 步离线文档预检门禁，并强制校验中英文 README 顶部双向语言切换互链。

## Impact

- `README.en.md`（新建英文项目主页）
- `README.md`（顶部徽章下方新增双向语言切换入口）
- `scripts/preflight-release.sh`（第 5 步扩展 `README.en.md` 校验与中英文双向互链校验）
- `openspec/specs/public-beta-release-engineering/spec.md`（通过 `openspec archive` 同步更新）
