# AuraCursor v0.1-b2 Release Notes（Public Beta 2）

> 发布状态：已打包预检通过（Tag 约定 `v0.1-b2`，本地产物 `dist/AuraCursor-0.1-b2-macos.zip` 已完成 Hardened Runtime 与 SHA-256 校验；如使用 Developer ID 重新签名公证，请同步刷新下方与 `packaging/homebrew/auracursor.rb` 的 SHA-256）。  
> 系统要求：**macOS 15.0 Sequoia 及以上**（Apple Silicon 已实机验证；零第三方依赖、完全本地离线、零 TCC 隐私权限）。

---

## ✨ 自 `v0.1-b1` 以来的核心新特性

### 1. 自定义零权限全局快捷键
- 两条系统级全局热键——**紧急恢复系统默认光标**（默认 `⌘⌥⇧R`）与**循环切换已保存方案**（默认 `⌘⌥⇧S`）——不再写死，支持在**自定义全局快捷键**弹窗（工具栏「生命周期与安全 → 自定义全局热键…」或菜单栏入口）中自由录制修改。
- 内置原生零 TCC 快捷键录制器：仅在设置弹窗处于录制态时通过窗口内局部监听捕获按键（按 `Esc` 取消录制不误关窗口，切走焦点自动解除监听并恢复热键），无需“辅助功能”或“输入监控”权限。
- 自动拦截纯修饰键、无修饰普通按键与高频系统保留键（如 `⌘Q`、`⌘W`、`⌘C/V/X/A/Z/S` 等）；若新组合键被系统或其他应用占用，自动回滚至原绑定并提示原因。
- 支持单条还原与一键**恢复默认系统热键**，旧版 `preferences.json` 升级后自动回退默认值。

### 2. 方案级直达全局快捷键与双向冲突保护
- 可在**自定义全局快捷键**弹窗的「已保存方案直达快捷键」列表中，为任意已保存光标方案单独绑定全局直达热键（例如 `⌘⌥1`、`⌘⌥2`），在任意前台应用中一键直达目标方案，无需反复循环切换。
- **双向全局冲突保护**：系统热键与所有方案热键两两全局互斥；修改系统热键时自动校验不与任何方案冲突，修改方案热键时同样校验不与系统热键或其他方案冲突，系统占用时自动回滚旧绑定。
- **完整生命周期同步**：同名覆盖保存方案时自动保留原方案 `id` 与已绑定的快捷键；删除方案时自动注销对应的 Carbon 全局热键；点击「恢复默认系统热键」会保留不冲突的方案绑定，仅清空与默认 `⌘⌥⇧R` / `⌘⌥⇧S` 冲突的方案快捷键并提示用户；支持单条清除与「清除全部方案快捷键」。

### 3. 6 套离线视觉风格预设 + 原子批量调色与单步撤销
- 在底部检查器的「风格预设」菜单新增 **6 套离线 CoreGraphics 视觉预设**：**还原原色、赛博青光、暖琥珀、护眼高对比黄、矢量柔光紫、曜石投影**，点选即可为当前选中光标套用完整配色与柔和阴影组合。
- 新增「批量应用」菜单，支持将当前视觉效果一键原子应用到**整套指针包**（组内条目 ≥2 项时可用）或**当前全部已应用系统角色**，并支持一键**整套指针包还原原色**、**全部已应用角色还原原色**以及**撤销上次批量调色**（单次原子写盘恢复批量前逐条目效果）。
- 严格遵循安全边界：批量修改仅更新本地元数据，绝不改动原始光标文件，也不将未应用条目自动绑定到系统角色；批量操作前自动预检受影响角色，自动隔离当前生效的按应用规则临时覆盖，并在末尾仅执行单次系统光标刷新避免闪烁。

### 4. 按应用规则直接绑定已保存方案 & 零权限本地应用搜索
- 按前台应用自动规则新增动作模式 **「切换为已保存方案」**：可将常用软件直接绑定到已保存的混搭或整包方案，切入该应用时先校验方案有效性再自动切换，离开应用或目标方案被删除时立即无损恢复用户基线；若目标方案已被移除，规则行会展示醒目告警并支持一键重绑。
- **实时搜索与本地已安装应用自动发现**：规则弹窗顶部新增统一搜索框，支持按应用名称、Bundle ID、已绑定方案名、规则动作或预设分类实时筛选；后台异步浅层扫描 `/Applications`、`~/Applications`、`/System/Applications`（最多 2 层、不深入 `.app/Contents/`）并自动去重，无需手动在访达中翻找未运行的 `.app`，全程零网络请求、零额外权限。

### 5. 原生 Stitch 玻璃工坊风格 macOS 应用图标（`AppIcon`）与体验细节
- 新增纯 Swift + CoreGraphics 离线确定性图标生成脚本（`scripts/generate-app-icon.swift`）与完整 `Assets.xcassets/AppIcon.appiconset`（`16pt` 至 `512pt` `@1x`/`@2x` 全尺寸，最高 `1024×1024`），打包产物原生内嵌 `AppIcon.icns` 与 `Assets.car`。
- **菜单栏方案直达快捷键角标**：在顶部菜单栏的已保存方案列表中，为绑定了直达热键（且全局热键总开关开启）的方案直接显示快捷键提示。
- **首次启动与安全说明升级**：在「欢迎使用 AuraCursor / 使用与安全说明」弹窗新增「录屏与多屏表现说明」，提前告知系统截图/录屏对 CGS 多帧动画图集光标的渲染边界与一键规避方式。

---

## 🔧 稳定性加固与文档对齐

- **批量撤销与规则守卫加固**：将批量调色撤销升级为单次原子写盘（避免逐条写入的半成功状态）；优化按应用规则搜索使其同步匹配目标方案的最新名称；收紧删除方案时退出覆盖的规则模式判定；加固快捷键录制器的窗口作用域、暂停态同步与失败重试行为。
- **全 9 种输入格式语料回归与规格补齐**：核心回归测试扩充至 **107 项**（完整覆盖 `.cur` / `.ani` / UTF-8 & UTF-16LE & GB18030 `Install.inf` / `.zip` / `.cape` 往返 / Xcursor 静态与动画主题 / PNG & 多帧 GIF 转换 / SVG 1x–3x 矢量包及跨格式负向畸形安全语料，严格校验源文件 SHA-256 不变与零临时目录泄漏）；修复 `openspec/specs/track-ab-review-hardening/spec.md` 遗留占位说明，同步更新 `README.md`、`docs/release-checklist.md` 与 `docs/e2e-computer-use-playbook.md`（新增 TC-09 至 TC-11 端到端回归用例）。

---

## 📹 已知限制：录屏、截图与远程桌面表现

- **静态自定义光标（`.cur` / 单帧 PNG / SVG）**：在 macOS 15 实测中，系统截图（`screencapture -C`）可正常捕获自定义静态光标。
- **多帧动画光标（`.ani` / 动态 GIF / 动画 Xcursor）**：受 macOS CoreGraphics 垂直多帧图集（sprite strip）机制限制，系统自带截图可能会把整条垂直序列图一起截出，QuickTime Player 等系统录屏存在已知的光标画面异常/损坏问题（详见 [`docs/spike-cgs-result.md`](spike-cgs-result.md) 第 2.8 节说明及 [Mousecape #204](https://github.com/alexzielenski/Mousecape/issues/204)；注：QuickTime 录屏未在本机 Spike 中单独实测）；本机实测中部分远程桌面软件则仅渲染第 0 帧。
- **实用规避建议**：
  1. 录屏或截图演示前，可通过**方案直达快捷键** / `⌘⌥⇧S` / 菜单栏快速切换至一套**静态光标方案**，或按 `⌘⌥⇧R` 临时还原系统默认指针；
  2. 可在**按应用规则**中为 QuickTime Player、OBS 等录屏应用配置「自动回退系统默认」或「切换为已保存方案」（并选择一套静态方案），实现进入自动切换、离开自动恢复。

---

## ⬆️ 安装与升级指引

### 方式一：直接下载 GitHub Release 压缩包（推荐测试体验）
1. **升级前准备**：若当前正在运行旧版 `v0.1-b1`，请先按 `⌘Q`（或在菜单栏点击「退出 AuraCursor」）正常退出应用，让系统光标自动恢复默认。
2. 下载本版本产物 `AuraCursor-0.1-b2-macos.zip`，解压后将 `AuraCursor.app` 拖入 `/Applications` 覆盖旧版。
3. **解除未公证测试包 Gatekeeper 隔离**（若本包未经过 Apple Developer ID 公证，首次打开被系统拦截时在终端执行一次即可）：
   ```bash
   xattr -cr /Applications/AuraCursor.app
   ```
4. **配置平滑继承**：`~/Library/Application Support/AuraCursor` 下的 `library/`、`preferences.json`、`schemes.json` 与 `app-rules.json` 均 100% 向后兼容旧版数据，无需重新导入或重新配置。

### 方式二：通过 Homebrew Cask 安装 / 升级
> 仓库已同步更新 Cask 模板：[`packaging/homebrew/auracursor.rb`](../packaging/homebrew/auracursor.rb)（已对齐 `version "0.1,2"`、`v0.1-b2` Tag 约定与当前预检包 `sha256`；若发布至 Tap 前使用 Developer ID 重新签名公证，请同步刷新 `sha256`）。

待维护者完成 Tap 同步后，可执行以下命令安装或升级（未公证测试阶段如被拦截可配合 `--no-quarantine` 或上述 `xattr -cr`）：

```bash
# 安装（替换为实际发布的 Tap 名称）
brew install --cask <TAP_OWNER>/<TAP_NAME>/auracursor

# 从旧版升级
brew upgrade --cask auracursor
```

---

## 🔐 产物校验和（SHA-256）

> 注：以下为本地 `--unsigned`（Ad-hoc + Hardened Runtime）预检包 `dist/AuraCursor-0.1-b2-macos.zip` 的 SHA-256（已同步写入 `packaging/homebrew/auracursor.rb`）；若后续使用 Apple Developer ID 签名公证重打正式包，请以新产出的 `.sha256` 刷新本表与 Cask。

| 产物文件名 | SHA-256 |
|---|---|
| `AuraCursor-0.1-b2-macos.zip` | `29102f628dba0e836a7911fcc02e57a96ca6eba2d733f28eb482574767cf8fe5` |

下载后可使用以下命令校验文件完整性：

```bash
shasum -a 256 -c AuraCursor-0.1-b2-macos.zip.sha256
```
