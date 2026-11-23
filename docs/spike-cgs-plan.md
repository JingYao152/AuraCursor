# CGS 技术 Spike 计划

> 目标：用 2–3 天回答一个 go/no-go 问题——AuraCursor 能否在目标 macOS 上稳定地注册、保持并恢复系统光标。
> 关联：`PRD.md` 9.3 / 9.11、`product-exploration-report.md` 第 6 / 8 节。
> 日期：2026-11-22

## 1. 要证明什么

1. 能注册 Normal Select 自定义光标，并在 Finder、Preview、Chrome、Figma 中真实生效——不是 `kCGErrorSuccess` 假成功。
2. 能通过 `CGSCopyRegisteredCursorImages` 回读确认注册结果；能备份并恢复原始光标。
3. 能识别 macOS 26/27 的键名差异（`Arrow` vs `ArrowS`、`IBeam` vs `IBeamS`）并做映射。
4. 退出、睡眠唤醒、显示器热插拔后能恢复或重应用；失败时回到系统光标，不空白。
5. 不需要关闭 SIP、不需要 root；是否触发 TCC 权限有明确结论。

## 2. 不在 spike 内

- SwiftUI 面板、四种格式导入、校准器、动画播放、完整登录自启。
- 多角色、多显示器不同光标、矢量渲染。
- 签名、公证、自动更新。

## 3. 环境

- macOS 15、26、27 各一台（本机 + 云 Mac / 虚拟机；没有 27 就标注“未验证”，不宣称支持）。
- Apple Silicon 为主；有一个 Intel 参照更好。
- 显示器：内置 Retina + 一个外接 1x 或 2x；条件允许再测拔插与改缩放。
- 用独立测试账户或虚拟机，不在日常主力账户上裸测。

## 4. 最小实现

- 一个 Swift CLI（Swift Package），不引入 UI 框架。
- CGS 调用集中在一个 `CursorEngine` 隔离层；私有符号用显式声明或 `dlsym`，不散落在调用点。
- 命令：
  - `snapshot`：回读并保存当前注册的光标图像。
  - `apply <image> --hotspot x,y`：注册测试光标，回读校验。
  - `restore`：恢复 snapshot。
  - `status`：打印当前键名、回读结果、错误码。
- 测试光标：生成 32×32 与 64×64 两张高对比图，热点分别用 `(0,0)` 与 `(16,16)`。
- 安全：注册前必须 `snapshot`；任何失败或异常退出都调用 `restore`；`restore` 失败时打印可复制的恢复步骤。

## 5. 测试矩阵

| # | 系统 | 场景 | 期望 | 结果 |
|---:|---|---|---|---|
| 1 | 15 | apply → 回读 → restore，3 次 | 回读图像变化；restore 后与原图一致 | 待测 |
| 2 | 15 | Finder / Preview / Chrome / Figma | 光标可见且位置正确 | 待测 |
| 3 | 15 | 睡眠/唤醒 20 次 | 光标可见；失败 3 秒内恢复系统默认 | 待测 |
| 4 | 15 | 显示器拔插/改缩放 5 次 | 不崩溃、不空白；可 restore | 待测 |
| 5 | 26 | 同 #1–#4 | 同上；重点验证 `ArrowS`/`IBeamS` | 待测 |
| 6 | 26 | QuickTime 录屏 | 记录自定义光标是否进入录像 | 待测 |
| 7 | 27 | 同 #5–#6 | 同上；重点验证 `CGSRemoveRegisteredCursor` 的 `1000` 错误 | 待测 |
| 8 | 全部 | `kill -9` 后重新运行 `restore` | 能从 snapshot 恢复；记录“即时恢复需 helper”的结论 | 待测 |
| 9 | 全部 | TCC / SIP / root 检查 | 零 TCC；SIP 未关闭；未使用 root | 待测 |

## 6. 通过标准

- 每个目标系统上 apply / 回读 / restore 3/3 通过；回读确认实际图像变化。
- 26/27 上至少 Finder、Preview、Chrome、Figma 四类应用能正确显示；例外要记录。
- 20 次睡眠唤醒、5 次显示器变化后不出现无法恢复的空白光标。
- 不关闭 SIP、不使用 root；TCC 需求有明确结论。
- 任一目标系统无法 apply 或 restore → 该系统 no-go；≥2 个目标系统失败 → 按 PRD 9.11 停止。

## 7. 交付物

- `spike/`：最小 CLI 与 `CursorEngine` 隔离层；可弃用，但接口结论要保留。
- `docs/spike-cgs-result.md`：测试矩阵实际结果、API 符号与键名、失败模式、go/no-go 结论。
- 更新 `PRD.md` 9.3 与风险表中的 CGS 条目。

## 8. 时间盒

- **第 1 天**：Swift Package、snapshot/apply/restore、26/27 键名映射与回读。
- **第 2 天**：应用兼容、睡眠唤醒、显示器拔插、restore 压力测试。
- **第 3 天**：补测、写结论、go/no-go；若提前证伪，直接停，不补功能。

## 9. 已知风险

- 私有符号可能随系统变化；**回读是唯一可信的成功判据**。
- `CGSRemoveRegisteredCursor` 对 `com.apple.coregraphics.*` 可能返回 `1000`；不要删除系统键，改用重新注册 snapshot 恢复。
- 在主力账户上测试可能短暂留下错误光标；先准备终端里的 `restore` 命令和重启兜底。
- QuickTime 录屏可能不显示系统光标；这是已知限制，先记录，不在 spike 内解决。
