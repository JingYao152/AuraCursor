# AuraCursor Public Beta 发布检查清单

对照 `docs/PRD.md` 第 6.3 节质量门槛与附录 C 验收清单，每次对外发布预编译包前逐项核对：

## 1. 自动化测试、Preflight 与 CI 门槛
- [ ] 本地离线执行 `./scripts/preflight-release.sh` 全部 `[PASS]`（覆盖 `cd spike && swift test --disable-sandbox`、零网络/零 TCC 静态红线扫描、两段式 `Info.plist` 版本展开校验、`packaging/homebrew/auracursor.rb` 语法与版本一致性校验、Debug 构建、`--unsigned` Release 打包与 `.zip.sha256` 核验）。
- [ ] GitHub Actions 工作流 [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) 在 `macos-15` 上全绿通过。
- [ ] Release 构建已启用 `ENABLE_HARDENED_RUNTIME = YES`，`codesign --verify --deep --strict` 通过，且 `codesign -dvv` 的 `CodeDirectory` 包含 `runtime` 标志。

## 2. Hardened Runtime 与 13 角色全链路实机核验
- [ ] 在 Release + Hardened Runtime 构建下，应用系统箭头（Arrow）、文本光标（IBeam）、手型光标（Hand）及缩放/十字准星等 13 个可应用系统角色，1 秒内生效且回读一致；交互式角色重绑定后实时生效。
- [ ] 单独恢复某一角色时，其余已应用角色（含 Dock 覆盖）不受影响；点击“恢复全部系统光标”或触发全局紧急恢复热键（默认 `⌘⌥⇧R`，支持自定义）后全部还原且 `snapshot/` 目录已清理。
- [ ] 验证高阶场景：左手镜像模式、动画光标调速（`.ani` / 多帧 GIF / 动画 Xcursor）、CoreGraphics 非破坏性染色/柔光阴影、按应用光标规则切换、浅深色外观联动、全局方案循环热键（默认 `⌘⌥⇧S`，支持自定义及冲突回滚）及菜单栏“切回上一套方案”均正常生效。
- [ ] 退出应用（`Cmd-Q` / 菜单栏退出）与“恢复并移除”100% 恢复系统默认光标并注销 `SMAppService` 登录项。
- [ ] 强杀进程（`kill -9`）后重新启动：系统默认光标立即恢复、展示异常退出横幅且不静默自动重应用；若用户不点击“重新应用”并正常退出，再次重启不复活上次光标。
- [ ] 睡眠唤醒、外接显示器拔插/改缩放后，光标保持可见（自定义或自动回退系统默认），不崩溃、不空白。

## 3. 首次体验、校准与诊断隐私
- [ ] 全新用户环境首次启动自动展示一屏知情说明；确认后重启不再弹出；工具栏“使用与安全说明…”可随时重新查阅；内置离线浅深双主题 SVG 入门包可一键导入并应用。
- [ ] 校准热点后在 1x / 2x 显示器点击靶心偏差 ≤1 源像素 / 点；取消与恢复默认热点有效。
- [ ] 工具栏与菜单栏“导出诊断包…”可成功保存 JSON 文件；人工抽查文件内容，确认不含本机用户名、完整文件路径或光标文件内容。
- [ ] 抓包验证（或离线断网运行）确认默认零网络请求，零 TCC 权限弹窗（无需辅助功能 / 输入监控 / 完全磁盘访问）。

## 4. 真实指针包、公证分发与 Homebrew Cask
- [ ] 使用至少 5 个真实社区下载的指针包（覆盖 `.cur` / `.ani` / 文件夹+`Install.inf` / `.zip` / `.cape` / Xcursor / PNG / GIF / SVG）手测导入、预览与整包应用，确认源文件哈希未变化。
- [ ] 若提供预编译包：通过 `./scripts/release.sh` 完成 Developer ID 签名、Apple 公证（`notarytool`）与 `stapler staple`，并在一台无开发环境的干净 Mac 上双击打开通过 Gatekeeper 检查（无需右键绕过）。
- [ ] 随 GitHub Release（Tag 约定 `v<VERSION>-b<BUILD>`）附带 `AuraCursor-<VERSION>-b<BUILD>-macos.zip`、`.sha256` 校验文件及已测试 macOS 版本声明。
- [ ] 同步更新 [`packaging/homebrew/auracursor.rb`](../packaging/homebrew/auracursor.rb) 中的 `version`、`sha256`（发布至 Tap 前须替换 `:no_check`）及仓库 `<OWNER>`，并通过 `ruby -c packaging/homebrew/auracursor.rb` 与 `brew audit --cask` 校验。
