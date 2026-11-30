# AuraCursor Public Beta 发布检查清单

对照 `docs/PRD.md` 第 6.3 节质量门槛与附录 C 验收清单，每次对外发布预编译包前逐项核对：

## 1. 自动化测试与构建门槛
- [ ] `cd spike && swift test --disable-sandbox` 全部通过（含 `DiagnosticLoggerTests` 与 `CorpusRegressionTests` ≥20 个有效样本与负向安全样本）。
- [ ] `cd app && xcodegen generate` 无报错，Debug 与 Release 构建均通过。
- [ ] Release 构建已启用 `ENABLE_HARDENED_RUNTIME = YES`，`codesign --verify --deep --strict` 通过。

## 2. Hardened Runtime 与核心三角色实机核验
- [ ] 在 Release + Hardened Runtime 构建下，应用系统箭头（Arrow）、文本光标（IBeam）与手型光标（Hand），1 秒内生效且回读一致。
- [ ] 单独恢复手型或文本光标时，其余已应用角色（含 Dock 覆盖）不受影响；点击“恢复全部系统光标”后全部还原且 `snapshot/` 目录已清理。
- [ ] 退出应用（`Cmd-Q` / 菜单栏退出）与“恢复并移除”100% 恢复系统默认光标并注销 `SMAppService` 登录项。
- [ ] 强杀进程（`kill -9`）后重新启动：系统默认光标立即恢复、展示异常退出横幅且不静默自动重应用；若用户不点击“重新应用”并正常退出，再次重启不复活上次光标。
- [ ] 睡眠唤醒、外接显示器拔插/改缩放后，光标保持可见（自定义或自动回退系统默认），不崩溃、不空白。

## 3. 首次体验、校准与诊断隐私
- [ ] 全新用户环境首次启动自动展示一屏知情说明；确认后重启不再弹出；工具栏“使用与安全说明…”可随时重新查阅。
- [ ] 校准热点后在 1x / 2x 显示器点击靶心偏差 ≤1 源像素 / 点；取消与恢复默认热点有效。
- [ ] 工具栏与菜单栏“导出诊断包…”可成功保存 JSON 文件；人工抽查文件内容，确认不含本机用户名、完整文件路径或光标文件内容。
- [ ] 抓包验证（或离线断网运行）确认默认零网络请求，零 TCC 权限弹窗（无需辅助功能 / 输入监控）。

## 4. 真实野生指针包与公证分发
- [ ] 使用至少 5 个真实社区下载的指针包（覆盖 `.cur` / `.ani` / 文件夹+`Install.inf` / `.zip`）手测导入、预览与整包核心角色一键应用，确认源文件哈希未变化。
- [ ] 若提供预编译包：通过 `./scripts/release.sh` 完成 Developer ID 签名、Apple 公证（`notarytool`）与 `stapler staple`，并在一台无开发环境的干净 Mac 上双击打开通过 Gatekeeper 检查（无需右键绕过）。
- [ ] 随 GitHub Release 附带 `.zip`、`.sha256` 校验文件及已测试 macOS 版本声明。
