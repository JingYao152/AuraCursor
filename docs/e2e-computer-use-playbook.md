# AuraCursor 端到端自动化验收剧本（Claude Code Computer Use）

> 目标执行者：Claude Code（Computer Use + Bash 工具协同）  
> 覆盖规格：`desktop-glass-shell`、`live-cursor-playground`、`hotspot-calibration-studio`、`cgs-lifecycle-resilience`、`customizable-global-hotkeys`、`per-scheme-hotkeys`、`batch-visual-effects`、`app-rules-scheme-and-search`  
> 适用版本：macOS 15+（Apple Silicon / 本地 Debug 或 Release 构建）

---

## 0. 执行规则与安全护栏

1. **双重断言原则**：每个用例同时执行 **UI 视觉确认（截图）** 与 **命令行状态断言（`aura-spike status` + `session.json` + `snapshot/`）**，不得仅凭界面文案判定通过。
2. **基线记录**：执行前先跑一次 `aura-spike status` 记录系统默认 `com.apple.coregraphics.Arrow` 的原始尺寸、热点和图像数（macOS 15 常见为 `size=17x23 hotspot=(4,4) frames=1 images=4`），后续所有“恢复系统默认”断言均以此基线为准。
3. **动画光标截图说明**：在远程会话或系统截图中，`.ani` 动画光标可能只显示第 0 帧；动画验收以 `aura-spike status` 回读 `frames > 1` 及界面显示“动画 N 帧”为准，不以单张截图静止判失败。
4. **中断兜底**：任何用例失败或提前终止时，MUST 在结束前执行以下紧急恢复命令，确保不残留异常光标：
   ```bash
   killall AuraCursor 2>/dev/null || true
   ${REPO_ROOT:-.}/spike/.build/debug/aura-spike remove --key com.apple.coregraphics.Arrow
   ```

---

## 1. 前置检查（Pre-flight）

在 Bash 中运行以下命令，确认可执行文件与测试库就绪：

```bash
REPO_ROOT="$(git rev-parse --show-toplevel)"
APP="$REPO_ROOT/app/build/Build/Products/Debug/AuraCursor.app"
SPIKE="${REPO_ROOT:-.}/spike/.build/debug/aura-spike"
SUPPORT="$HOME/Library/Application Support/AuraCursor"

test -d "$APP" && echo "APP_OK" || echo "APP_MISSING"
test -x "$SPIKE" && echo "SPIKE_OK" || echo "SPIKE_MISSING"
ls -la "$SUPPORT/library"
"$SPIKE" status
```

**前置通过条件**：
- `APP_OK` 且 `SPIKE_OK`；
- 本地库中至少包含 2 个光标条目（建议包含静态 `.cur` 与动画 `.ani`，若为空请先用 `--open` 导入测试文件）；
- 初始 `com.apple.coregraphics.Arrow` 为系统默认状态。

---

## 2. 自动化测试用例

### TC-01：启动基线与引擎健康检查

- **前置**：清理旧进程与旧会话（`killall AuraCursor 2>/dev/null || true; rm -f "$SUPPORT/session.json"; rm -rf "$SUPPORT/snapshot"`）。
- **步骤**：
  1. 执行 `open "$APP"`，等待 2 秒。
  2. 截图主窗口。
- **断言**：
  - 顶部工具栏状态胶囊显示 **“系统箭头：默认”**（灰色圆点）。
  - 无红色“引擎受限”或橙色“上次异常退出”横幅。
  - 左侧边栏显示已入库的光标列表与底部“共 N 个光标”统计。

---

### TC-02：Live Cursor Playground 实时试玩与靶心落点

- **步骤**：
  1. 在左侧边栏点击选中一个静态 `.cur` 条目。
  2. 将鼠标移入中央 **Live Cursor Playground** 舞台区域，截图确认左上角试玩状态胶囊变为绿色 **“试玩中 · 真实光标”**。
  3. 依次点击舞台右上角的 **浅色**、**深色**、**棋盘格** 切换按钮，截图确认画布底色随选项变化；点击 **放大镜** 按钮，确认左下角“热点放大镜”浮层可正常显示/隐藏。
  4. 将鼠标移动到模拟按钮 **“悬停并点击测试按钮”** 上并点击一次；再移动到右侧靶心区域点击一次，截图确认靶心下方显示 **“偏差 (±X, ±Y) px”** 且靶心内出现落点标记。
  5. 将鼠标移出舞台到左侧边栏，截图确认试玩状态胶囊恢复为 **“移入舞台试玩”**。
  6. 在左侧边栏点击一个动画 `.ani` 条目，将鼠标移入舞台确认无崩溃且状态胶囊切换为 **“试玩中 · 真实光标”**。
- **断言**：
  - 全程未修改系统全局箭头：`"$SPIKE" status` 仍为系统默认基线。

---

### TC-03：热点校准工作台与键盘微调

- **步骤**：
  1. 选中任意 `.cur` 条目，记录底部检查器当前热点坐标 `(x0, y0)`。
  2. 点击底部操作栏 **“校准热点…”**，截图确认校准工作台弹出（包含棋盘格底纹与坐标读数）。
  3. 在工作台内按 **右方向键** 1 次，确认 X 坐标 `+1`；按 **Shift + 下方向键** 1 次，确认 Y 坐标 `+10`（若触边则钳制在图像宽高减 1 内）。
  4. 点击 **“取消”**，确认弹窗关闭且底部检查器热点仍为 `(x0, y0)`。
  5. 再次点击 **“校准热点…”**，按 **右方向键** 1 次后点击 **“保存”**，确认底部检查器热点已更新为 `(x0 + 1, y0)`。
  6. 再次进入校准工作台，点击 **“恢复文件默认”** 并 **“保存”**，还原测试样本热点。
- **断言**：
  - 取消不持久化，保存后立即反映在检查器与 `~/Library/Application Support/AuraCursor/library/library.json`。

---

### TC-04：应用系统箭头、关窗常驻与菜单栏一键恢复（CGS-01 1.1 / CGS-02 2.2）

- **步骤**：
  1. 选中一个热点有效的光标，点击底部 **“应用到系统箭头”**，等待 1 秒。
  2. 截图确认工具栏胶囊变为绿色 **“系统箭头：<文件名>”**，且工具栏与操作栏出现 **“恢复系统光标”**。
  3. Bash 断言：
     ```bash
     "$SPIKE" status
     cat "$SUPPORT/session.json"
     ls -la "$SUPPORT/snapshot/manifest.json"
     ```
     验证：`Arrow` 尺寸/热点与所选光标一致；`session.json` 中 `activeSessionApplied: true`、`cleanExit: false`；`snapshot/manifest.json` 存在且记录了初始系统默认 `17x23`。
  4. 按 `Cmd-W`（或点击窗口左上角红色关闭按钮）关闭主窗口，等待 1 秒。
  5. Bash 断言：
     ```bash
     pgrep -x AuraCursor
     "$SPIKE" status
     ```
     验证：进程仍在运行，且系统箭头仍保持自定义光标。
  6. 点击 macOS 顶部菜单栏中的 **AuraCursor 图标**，截图确认菜单显示 **“已应用：<文件名>”** 与 **“恢复系统光标”**。
  7. 点击菜单栏中的 **“恢复系统光标”**，等待 1 秒后执行 `"$SPIKE" status`，验证已恢复为系统默认 `17x23`，且 `$SUPPORT/snapshot` 已清理。
  8. 再次点击菜单栏图标 → 点击 **“打开 AuraCursor 主窗口”**，截图确认主窗口重新唤起且状态胶囊显示 **“系统箭头：默认”**。

---

### TC-05：连续快速切换多光标防竞态与原始快照保护（CGS-01 1.6）

- **步骤**：
  1. 在未应用状态下，依次选中并点击应用光标 A。
  2. 在 Bash 记录首次原始快照校验和：
     ```bash
     shasum "$SUPPORT/snapshot/manifest.json"
     ```
  3. 在 2 秒内快速点击边栏光标 B → 点击“应用到系统箭头” → 点击边栏光标 C（或切换回 A）→ 点击“应用到系统箭头”。
  4. 等待 1 秒后执行：
     ```bash
     "$SPIKE" status
     shasum "$SUPPORT/snapshot/manifest.json"
     ```
  5. 点击 **“恢复系统光标”**，再次运行 `"$SPIKE" status`。
- **断言**：
  - 连续切换过程中 `snapshot/manifest.json` 校验和保持不变（未被中间自定义光标覆盖）；
  - 最终生效光标与最后一次点击的条目及 UI 高亮状态一致；
  - 恢复后系统箭头完整回到基线 `17x23`。

---

### TC-06：正常退出恢复与重开自动恢复（CGS-02 2.1）

- **步骤**：
  1. 选中一个热点有效的光标并点击 **“应用到系统箭头”**，确认生效。
  2. 按 `Cmd-Q`（或菜单栏点击 **“退出 AuraCursor”**）正常退出应用，等待 1.5 秒。
  3. Bash 断言：
     ```bash
     pgrep -x AuraCursor || echo "EXITED_OK"
     "$SPIKE" status
     cat "$SUPPORT/session.json"
     ```
     验证：输出 `EXITED_OK`；`Arrow` 已恢复为系统默认基线；`session.json` 中 `cleanExit: true`、`activeSessionApplied: false`、`lastAppliedEntryID` 非空。
  4. 执行 `open "$APP"` 重新启动，等待 2 秒后截图并运行 `"$SPIKE" status`。
- **断言**：
  - 重开后自动重新应用了上次选择的光标，UI 状态胶囊与 `aura-spike status` 均匹配该光标。

---

### TC-07：崩溃/强退（`kill -9`）自动兜底与异常恢复横幅（CGS-02 2.4）

- **步骤**：
  1. 确保当前处于已应用自定义光标状态（可承接 TC-06）。
  2. 在 Bash 模拟进程崩溃强退并立即重开：
     ```bash
     killall -9 AuraCursor
     sleep 1
     open "$APP"
     sleep 2
     ```
  3. 截图主窗口，并运行 `"$SPIKE" status` 与 `cat "$SUPPORT/session.json"`。
  4. 点击主窗口橙色恢复横幅右侧的 **“重新应用上次光标”**，等待 1 秒后截图并运行 `"$SPIKE" status`。
- **断言**：
  - 重开后顶部出现橙色横幅 **“上次异常退出，已恢复系统光标。为保证安全未自动重新应用，请确认后手动启用。”**；
  - 工具栏状态胶囊为 **“系统箭头：默认”**，`aura-spike status` 确认系统箭头已自动还原为默认基线；
  - `session.json` 已被修正为 `activeSessionApplied: false, cleanExit: true`；
  - 手动点击“重新应用上次光标”后，横幅消失且自定义光标重新生效。

---

### TC-08：“恢复并移除”彻底重置（CGS-02 2.3）

- **步骤**：
  1. 在已应用状态下，记录当前库条目数（`ls "$SUPPORT/library" | wc -l`）。
  2. 点击顶部工具栏盾牌图标（**生命周期与安全**）→ 点击 **“恢复并移除…”**。
  3. 截图确认弹出二次确认对话框，且文案明确说明不会删除光标库与用户原始文件。
  4. 点击 **“恢复并移除”** 确认按钮，等待 1 秒后截图。
  5. Bash 断言：
     ```bash
     "$SPIKE" status
     test ! -f "$SUPPORT/session.json" && echo "SESSION_CLEARED"
     test ! -d "$SUPPORT/snapshot" && echo "SNAPSHOT_CLEARED"
     ls "$SUPPORT/library" | wc -l
     ```
- **断言**：
  - 系统箭头恢复为默认基线；
  - 输出 `SESSION_CLEARED` 与 `SNAPSHOT_CLEARED`；
  - 主窗口显示重置完成信息横幅，且左侧边栏与 `$SUPPORT/library` 中的光标条目数量保持不变。

---

### TC-09：自定义全局快捷键、方案级直达热键与双向冲突保护（`customizable-global-hotkeys` / `per-scheme-hotkeys`）

- **前置**：应用已启动且本地库至少有 2 个可应用光标；分别应用并保存两套命名方案（例如 `回归方案A`、`回归方案B`）。
- **步骤**：
  1. 点击顶部工具栏盾牌图标（**生命周期与安全**）→ 点击 **“自定义全局热键…”**，截图确认弹窗标题为 **“自定义全局快捷键”**，顶部总开关 **“启用全局热键”** 开启，两条系统动作（`紧急恢复系统默认光标` 默认 `⌘⌥⇧R`、`循环切换已保存方案` 默认 `⌘⌥⇧S`）与下方 **“已保存方案直达快捷键”** 列表可见。
  2. 点击任意一条动作的快捷键胶囊进入录制态，按下 **`Esc`**，截图确认仅退出录制态且设置弹窗未关闭；再点击进入录制态，按下无修饰单键 `R` 或系统保留键 `⌘C`，确认顶部出现校验警告横幅且原快捷键未被覆盖。
  3. 为 `回归方案A` 录制直达快捷键（如 `⌘⌥1`），截图确认成功提示横幅及行内注册状态徽章。
  4. 尝试将 `回归方案B` 或任一系统动作（如“循环切换已保存方案”）录制为同一个 `⌘⌥1`，截图确认出现**双向冲突拦截**警告，原绑定保持不变。
  5. 点击 **“完成”** 关闭弹窗，将前台切换到 Finder 或终端，按下 `⌘⌥1`，等待 1 秒后执行 Bash 断言。
  6. 再次打开 **“自定义全局热键…”**，先将“循环切换已保存方案”修改为一个合法的非默认快捷键（例如 `⌘⌥⇧K`），确认 **“恢复默认系统热键”** 按钮变为可点击状态且 `回归方案A` 仍持有 `⌘⌥1`；点击 **“恢复默认系统热键”**，验证系统热键恢复为 `⌘⌥⇧R` / `⌘⌥⇧S` 且不冲突的 `回归方案A` 仍保留 `⌘⌥1`；最后点击 `回归方案A` 行尾 `xmark.circle` 清除按钮（悬停提示“清除此方案快捷键”）或 **“清除全部方案快捷键”** 验证清除闭环。
- **断言**：
  - Bash 校验持久化与状态回读：
    ```bash
    cat "$SUPPORT/preferences.json"
    cat "$SUPPORT/schemes.json"
    "$SPIKE" status
    ```
  - 绑定 `⌘⌥1` 后 `schemes.json` 中 `回归方案A` 持久化对应 `hotkey`（`keyCode` + `carbonModifiers`），在前台其他应用按下 `⌘⌥1` 后 `aura-spike status` 回读结果与 `回归方案A` 一致；
  - 清除后 `schemes.json` 中该方案不再包含 `hotkey`，全程无任何 macOS 辅助功能 / 输入监控 TCC 权限弹窗。

---

### TC-10：6 套离线风格预设、原子批量视觉效果与单步撤销（`batch-visual-effects`）

- **前置**：通过工具栏 **生命周期与安全** → **载入内置矢量套装** 载入一套多角色指针包（组内条目 ≥ 2），并记录该包内任意原始光标文件在 `$SUPPORT/library/` 下的校验和（`shasum`）。
- **步骤**：
  1. 在左侧边栏选中该指针包中的默认箭头条目，查看底部检查器（`CursorInspectorBar`），点击 **“风格预设”** 菜单，截图确认包含 6 套离线预设：**还原原色、赛博青光、暖琥珀、护眼高对比黄、矢量柔光紫、曜石投影**。
  2. 点击 **“赛博青光”**，确认仅当前选中条目在预览、侧边栏缩略图与 `$SUPPORT/library/library.json` 中更新为 `tintHex: "#06B6D4"`，同包其余条目尚未变更。
  3. 仅单独应用该指针包中的 **2 个角色**（例如默认箭头与文本光标），保留同包其余 3 个条目处于未应用状态；随后点击检查器 **“批量应用”** 菜单，截图确认包含 **“应用当前效果到整套指针包（N 项）”**、**“应用当前效果到全部已应用角色（M 项）”**、**“整套指针包还原原色”** 与 **“全部已应用角色还原原色”**。
  4. 点击 **“应用当前效果到整套指针包（N 项）”**，等待 1 秒后执行 Bash 校验 `library/library.json`、`session.json` 与 `aura-spike status`。
  5. 再点击 **“批量应用”** → **“整套指针包还原原色”**（或切换另一预设后点击 **“应用当前效果到全部已应用角色（M 项）”**），确认菜单出现 **“撤销上次批量调色”**。
  6. 点击 **“撤销上次批量调色”**，等待 1 秒后再次校验 `$SUPPORT/library/library.json` 与 `批量应用` 菜单。
- **断言**：
  - Bash 校验持久化与源文件哈希不变：
    ```bash
    cat "$SUPPORT/library/library.json"
    cat "$SUPPORT/session.json"
    "$SPIKE" status
    ```
  - 批量应用到整套指针包后，`$SUPPORT/library/library.json` 中同包所有条目的 `visualEffect` 原子更新一致，但原本未绑定到系统角色的 3 个条目不会自动写入 `$SUPPORT/session.json` 的 `appliedEntriesByRole`；
  - 执行 **“撤销上次批量调色”** 后，`$SUPPORT/library/library.json` 原子恢复为批量操作前的逐条目 `visualEffect` 状态，且单步撤销快照清空；
  - 原始光标文件的 `shasum` 全程保持不变（非破坏性处理），且已应用系统角色回读正常。

---

### TC-11：按应用规则绑定已保存方案与零权限本地应用搜索（`app-rules-scheme-and-search`）

- **前置**：已存在至少 1 套已保存方案（如 `回归方案A`），且当前系统基线已应用与 `回归方案A` 不同的自定义光标。
- **步骤**：
  1. 点击顶部工具栏 **“按应用规则”** 打开 **“按前台应用自动规则”** 弹窗，确认顶部搜索框显示占位提示 **“搜索应用名称、Bundle ID、方案或预设…”**，且无任何 TCC 权限弹窗。
  2. 在搜索框输入一个未运行的系统/本地应用名或 Bundle ID（如 `Safari`、`com.apple.Safari` 或 `Calculator`），截图确认 **“本地已安装应用”** 分区自动展开并实时过滤出匹配的去重 `.app` 条目（来自 `/Applications`、`~/Applications`、`/System/Applications` 浅层扫描）。
  3. 点击该本地应用旁的 **“添加”**，在上方 **“已配置规则”** 中将其动作下拉框切换为 **“切换为已保存方案”**，并在 **“目标方案”** 中选择 `回归方案A`。
  4. 仍在弹窗内，清空搜索框后改为输入方案名 `回归方案A`，确认 **“已配置规则”** 能按绑定方案名实时命中该规则；随后点击 **“完成”** 关闭弹窗。
  5. 打开并切入该目标应用作为前台应用，等待 1 秒后执行 `aura-spike status` 并检查菜单栏状态文案（应显示 **“按应用规则生效：<应用名>（切换方案：回归方案A）”**）。
  6. 切回 Finder（离开该目标应用），等待 1 秒后再次执行 `aura-spike status`；随后可选验证方案删除闭环：在保留至少 2 套已保存方案（含 `回归方案A` 与另一备用方案）的前提下删除 `回归方案A`，确认若处于覆盖态则立即还原用户基线，且重新打开规则弹窗时该规则行展示 **“原目标方案已从列表中移除”** 警告及 **“绑定为 <另一方案名>”** 一键重绑按钮（若删除的是最后一套已保存方案，则断言展示空态提示 **“暂无已保存方案，请先在主界面“方案”菜单保存当前光标配置。”**）。
- **断言**：
  - Bash 校验持久化与状态回读：
    ```bash
    cat "$SUPPORT/app-rules.json"
    "$SPIKE" status
    ```
  - `app-rules.json` 持久化 `mode: "applyScheme"` 与对应 `targetSchemeID`；
  - 切入目标应用时 `aura-spike status` 切换为 `回归方案A` 对应光标，切回 Finder 或删除目标方案时立即无损还原用户基线光标。

---

## 3. 验收汇总输出模板

执行完以上 11 项用例后，按以下表格输出最终报告，并在结束前确认系统光标已恢复为默认：

| 用例 | 名称 | UI 视觉结果 | CLI 回读结果 | 状态 | 备注/缺陷 |
|---|---|---|---|---|---|
| TC-01 | 启动基线与健康检查 | | | PASS / FAIL | |
| TC-02 | Playground 实时试玩与靶心 | | | PASS / FAIL | |
| TC-03 | 热点校准与键盘微调 | | | PASS / FAIL | |
| TC-04 | 关窗常驻与菜单栏一键恢复 | | | PASS / FAIL | |
| TC-05 | 连续快速切换与快照保护 | | | PASS / FAIL | |
| TC-06 | 正常退出与重开自动恢复 | | | PASS / FAIL | |
| TC-07 | `kill -9` 崩溃兜底与恢复横幅 | | | PASS / FAIL | |
| TC-08 | “恢复并移除”彻底重置 | | | PASS / FAIL | |
| TC-09 | 全局热键自定义与方案级直达热键 | | | PASS / FAIL | |
| TC-10 | 离线风格预设、批量视觉效果与单步撤销 | | | PASS / FAIL | |
| TC-11 | 按应用规则方案绑定与本地应用实时搜索 | | | PASS / FAIL | |
