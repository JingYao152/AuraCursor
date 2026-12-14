# AuraCursor Public Beta 发布检查清单

对照 `docs/PRD.md` 第 6.3 节质量门槛与附录 C 验收清单，每次对外发布预编译包前逐项核对：

## 1. 自动化测试、Preflight 与 CI 门槛
- [ ] 本地离线执行 `./scripts/preflight-release.sh` 全部 `[PASS]`（覆盖 `cd spike && swift test --disable-sandbox`、零网络/零 TCC 静态红线扫描、`app/AuraCursor.entitlements` 零键白名单、两段式 `Info.plist` 版本展开校验、`packaging/homebrew/auracursor.rb` 语法与版本一致性校验、全部 `.github/workflows/*.yml` YAML 校验、`./scripts/release.sh --check-config --self-test`、Debug 构建、`--unsigned` Release 打包与 `.zip.sha256` 核验）。
- [ ] GitHub Actions 工作流 [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) 在 `macos-15` 上全绿通过。
- [ ] Release 构建已启用 `ENABLE_HARDENED_RUNTIME = YES`，`codesign --verify --deep --strict` 通过，且 `codesign -dvv` 的 `CodeDirectory` 包含 `runtime` 标志。

## 2. Hardened Runtime 与 13 角色全链路实机核验
- [ ] 在 Release + Hardened Runtime 构建下，应用系统箭头（Arrow）、文本光标（IBeam）、手型光标（Hand）及缩放/十字准星等 13 个可应用系统角色，1 秒内生效且回读一致；交互式角色重绑定后实时生效。
- [ ] 单独恢复某一角色时，其余已应用角色（含 Dock 覆盖）不受影响；点击“恢复全部系统光标”或触发全局紧急恢复热键（默认 `⌘⌥⇧R`，支持自定义）后全部还原且 `snapshot/` 目录已清理。
- [ ] 验证高阶场景：左手镜像模式、动画光标调速（`.ani` / 多帧 GIF / 动画 Xcursor）、CoreGraphics 非破坏性染色/柔光阴影、按应用光标规则切换、浅深色外观联动、全局方案循环热键（默认 `⌘⌥⇧S`，支持自定义及冲突回滚）及菜单栏“切回上一套方案”均正常生效。
- [ ] 验证**方案级直达全局快捷键**：在“自定义全局快捷键”弹窗中为已保存方案录制/清除直达热键，确认前台任意应用按下后立即切换目标方案；验证系统热键与各方案热键的**双向冲突拦截**、同名覆盖保存保留原 `id` 与 `hotkey`、删除方案同步注销热键、系统占用冲突自动回滚，以及“恢复默认系统热键”仅清除与 `⌘⌥⇧R` / `⌘⌥⇧S` 冲突的方案绑定并保留其余方案绑定。
- [ ] 验证**离线视觉风格预设与原子批量调色/单步撤销**：在检查器中核验 6 套离线风格预设（还原原色、赛博青光、暖琥珀、护眼高对比黄、矢量柔光紫、曜石投影）仅更新当前选中项；验证将当前效果一键批量应用到**整套指针包**（组内 ≥2 项）与**全部已应用系统角色**、一键批量还原原色及“撤销上次批量调色”（单次原子写盘还原）；确认原始源文件哈希未变、未应用条目不会被自动绑定到系统角色、正在生效的按应用规则临时覆盖不被破坏，且仅触发单次系统光标刷新。
- [ ] 验证**按应用规则绑定已保存方案与本地零权限应用搜索**：在“按前台应用自动规则”弹窗中按应用名、Bundle ID、已绑定方案名或预设关键词实时过滤，确认后台浅层扫描 `/Applications`、`~/Applications`、`/System/Applications`（最多 2 层、不进入 `.app/Contents/`）去重展示未运行本地应用且无 TCC 权限弹窗；验证 `.applyScheme` 绑定已保存方案切入自动切换、离开应用或删除目标方案时立即无损还原基线，目标方案缺失时展示告警并可一键重绑；验证旧版 `preferences.json` / `schemes.json` / `app-rules.json` 向后兼容解码。
- [ ] 核对录屏/截图与端到端回归：确认静态自定义光标在系统截图可见，已知多帧动画光标在 QuickTime 录屏/系统截图下的限制与规避建议已在 `README.md`、`README.en.md` 及对应版本 Release Notes（如 `docs/release-notes-v0.2-b2.md`）中如实记录，并按 `docs/e2e-computer-use-playbook.md`（含 TC-09 至 TC-11）完成端到端回归。
- [ ] 退出应用（`Cmd-Q` / 菜单栏退出）与“恢复并移除”100% 恢复系统默认光标并注销 `SMAppService` 登录项。
- [ ] 强杀进程（`kill -9`）后重新启动：系统默认光标立即恢复、展示异常退出横幅且不静默自动重应用；若用户不点击“重新应用”并正常退出，再次重启不复活上次光标。
- [ ] 睡眠唤醒、外接显示器拔插/改缩放后，光标保持可见（自定义或自动回退系统默认），不崩溃、不空白。

## 3. 首次体验、校准与诊断隐私
- [ ] 全新用户环境首次启动自动展示一屏知情说明；确认后重启不再弹出；工具栏“使用与安全说明…”可随时重新查阅；内置离线浅深双主题 SVG 入门包可一键导入并应用；主窗口工具栏与菜单栏均可在“跟随系统 / 简体中文 / English”三态间免重启实时切换界面与诊断提示语言。
- [ ] 校准热点后在 1x / 2x 显示器点击靶心偏差 ≤1 源像素 / 点；取消与恢复默认热点有效。
- [ ] 工具栏与菜单栏“导出诊断包…”可成功保存 JSON 文件；人工抽查文件内容，确认不含本机用户名、完整文件路径或光标文件内容。
- [ ] 抓包验证（或离线断网运行）确认默认零网络请求（应用菜单、工具栏与菜单栏“检查更新…”仅显示当前版本标签并在用户主动点击时调用系统浏览器打开 GitHub Releases），零 TCC 权限弹窗（无需辅助功能 / 输入监控 / 完全磁盘访问）。

## 4. 真实指针包、公证分发与 Homebrew Cask
- [ ] 使用至少 5 个真实社区下载的指针包（覆盖 `.cur` / `.ani` / 文件夹+`Install.inf` / `.zip` / `.cape` / Xcursor / PNG / GIF / SVG）手测导入、预览与整包应用，确认源文件哈希未变化。
- [ ] 若提供正式公证预编译包：按 [`docs/signing-and-notarization.md`](signing-and-notarization.md) 配置 Developer ID 证书与 App Store Connect API Key / 钥匙串 Profile（本地可通过 `./scripts/setup-notary-profile.sh --check` 检查），通过 `./scripts/release.sh --require-notarization` 或 [`.github/workflows/release.yml`](../.github/workflows/release.yml) 完成签名、Apple 公证（`notarytool`）、`stapler staple` + `validate` 与 `spctl` 校验，并在干净 Mac 上双击打开通过 Gatekeeper 检查（无需 `xattr -cr`）。
- [ ] **首次启用正式公证发版前**：同步从 [`packaging/homebrew/auracursor.rb`](../packaging/homebrew/auracursor.rb) 与 `JingYao152/homebrew-tap` 的 `Casks/auracursor.rb` 中移除未公证 Beta 的 `caveats`（`xattr -cr` 提示）。
- [ ] 随 GitHub Release（Tag 约定 `v<VERSION>-b<BUILD>`）附带 `AuraCursor-<VERSION>-b<BUILD>-macos.zip`、`.sha256` 校验文件及已测试 macOS 版本声明。
- [ ] 同步更新 [`packaging/homebrew/auracursor.rb`](../packaging/homebrew/auracursor.rb) 中的 `version`（逗号格式，如 `"0.2,2"`）与 `sha256`（或通过 `.github/workflows/release.yml` 自动派发 `auracursor-release` 事件同步至 `JingYao152/homebrew-tap`），并通过 `ruby -c packaging/homebrew/auracursor.rb` 与 `brew tap JingYao152/tap` / `brew trust --tap JingYao152/tap` / `brew install --cask JingYao152/tap/auracursor` 验收。
