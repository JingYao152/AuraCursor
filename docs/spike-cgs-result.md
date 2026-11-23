# CGS Spike 结果（进行中）

> 日期：2026-11-22  
> 计划：[`spike-cgs-plan.md`](spike-cgs-plan.md)  
> 探针：`spike/c/aura_spike.c` + `spike/Sources/AuraSpike/`（Swift 版，Xcode 26.3）

## 1. 测试环境

| 项 | 值 |
|---|---|
| macOS | 15.8.1（24H32） |
| 芯片 | Apple M4（arm64） |
| 主显示器 | 3840×2160 |
| 账户 | 当前用户账户；apply 测试使用可回滚的内存快照 |

## 2. 已完成：只读探测

命令：

```bash
spike/c/aura-spike-c status
```

结果：

| 键 | 结果 | 尺寸 | 热点 | 帧数 | 图像表示数 |
|---|---|---|---:|---:|---:|
| `com.apple.coregraphics.Arrow` | ok | 17×23 | (4,4) | 1 | 4 |
| `com.apple.coregraphics.IBeam` | ok | 9×18 | (4,9) | 1 | 4 |
| `com.apple.coregraphics.ArrowS` | `1007`，data size 0 | — | — | — | — |
| `com.apple.coregraphics.IBeamS` | `1007`，data size 0 | — | — | — | — |

## 2.2 apply → 回读 → restore

命令：

```bash
spike/c/aura-spike-c apply --key com.apple.coregraphics.Arrow --hold 3
```

输出：

```text
snapshot before apply:
  com.apple.coregraphics.Arrow: ok size=17x23 hotspot=(4,4) frames=1 duration=0 images=4
applied red test cursor; holding 3 second(s)...
readback: MATCH
  com.apple.coregraphics.Arrow: ok size=32x32 hotspot=(0,0) frames=1 duration=0 images=1
restored original com.apple.coregraphics.Arrow
```

恢复后再跑 `status`，Arrow 回到 17×23、热点 (4,4)、4 个图像表示。

结论：macOS 15 上“快照 → 注册 → 回读 → 恢复”的 API 层闭环已跑通。注册返回成功不是唯一判据，回读确认了实际图像变化；但这次只做了注册与激活，屏幕上并没有看到光标变化，见 2.3。

## 2.3 可见性验证（已通过）

第一次 32×32 测试只调用了 `CGSRegisterCursorWithImages` + `CGSSetRegisteredCursor`，回读 MATCH，但肉眼不可见。对照 MaCursor / Mousecape 的应用流程后，探针补上了两步：

1. 注册前：`CoreCursorUnregisterAll` + `CoreCursorSet(0...43)`，清掉 core cursor 缓存；
2. 注册后：`CGSSetDockCursorOverride(true)` + 光标 scale 抖动 + `CGSSetSystemDefinedCursor(0)`，强制刷新当前光标。

命令：

```bash
spike/c/aura-spike-c apply --hold 15 --size 64
```

结果：

- 测试光标为 64×64 红/白/蓝同心方块，热点 (0,0)。
- hold 期间切到 Finder，用 `screencapture -C -x /tmp/aura-cursor-test.png` 截图；截图在指针位置捕获到该方块，证明系统实际渲染了新光标。
- 用户在同一轮测试中肉眼确认看到了红框光标。
- 回读 MATCH；restore 后 `status` 确认 Arrow 回到 17×23、热点 (4,4)、4 个图像表示。
- 截图未入库：包含当前桌面内容，仅保留为本地临时文件。

结论：只注册并激活不够；当前可复现的可见序列是 core cursor 重置 → 注册 → dock override / scale 抖动 / 系统箭头刷新。具体哪一步是必要条件尚未拆分。

## 2.4 应用层可见性

| 场景 | 结果 | 说明 |
|---|---|---|
| Finder / 桌面 | 可见 | 用户肉眼确认 + `screencapture -C` 截图确认 |
| Chrome `about:blank` | 可见 | 64×64 测试光标显示在空白页指针位置 |
| Preview 图片区域 | 被应用光标覆盖 | Preview 显示自己的十字光标，而不是被替换的 Arrow；应用请求了不同的 cursor |
| Preview 标题栏 / 工具栏 | 未定论 | 自动 warp 受鼠标移动干扰，截图未捕获到光标 |
| Figma | 未测试 | 本机未安装 |

结论：系统 Arrow 的替换在 Finder/桌面和 Chrome 中有效；应用自己设置的 cursor（如 Preview 图片区的十字）会覆盖系统 Arrow。MVP 只替换系统 Arrow，这一行为符合“系统光标替换”而非“强制覆盖所有应用光标”的边界。

## 2.5 Swift 版验证（已通过）

Xcode 26.3 安装后，用 `DEVELOPER_DIR` 指向 Xcode 构建，避免先等 `xcode-select` 切换：

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift build
```

首次构建修复了 `copy(key:)` 的 Swift 6 诊断：CFArray 元素改为先比较 `CFTypeID`，再强制转换为 `CGImage`。构建耗时 5.39 秒。

```bash
.build/debug/aura-spike selftest --size 64 --hold 15
```

结果：

```text
snapshotted com.apple.coregraphics.Arrow: 4 image(s)
readback com.apple.coregraphics.Arrow: size=ok hotspot=ok frames=ok
restored com.apple.coregraphics.Arrow
```

hold 期间在 Chrome `about:blank` 截图，指针位置捕获到 64×64 红/白/蓝光标；结束后 `status` 确认 Arrow 回到 17×23、热点 (4,4)、4 个图像表示。Swift 版与 C 版走的是同一条 core cursor 刷新序列。

## 2.6 `.cur` 解析器（AuraCursorCore）

`spike/Sources/AuraCursorCore/CurFile.swift` 实现了 IMP-01 的单文件解析：

- 校验 CUR 头（reserved=0、type=2、条目数 1...256）。
- 解析 16 字节目录项：热点、字节数、偏移；限制单文件 ≤10 MB、单图边长 ≤1024 px。
- 支持 DIB 1/4/8/24/32 bpp、调色板、AND 掩码、32 bpp alpha、自底向上/自顶向下行；也支持 PNG 条目。
- 多尺寸条目全部解码，`primary` 取面积最大者；热点越界时回退到图像中心并标记 `needsCalibration`。
- 错误为中文 `LocalizedError`，损坏/截断/ICO/超大输入不会崩溃。

测试（14 个，全部通过）：

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

覆盖 32/24/8/4/1 bpp、PNG、多尺寸选择、热点越界、ICO、截断目录/像素、空文件、10 MB 限制、1024 px 限制。CLI 可检查单文件并导出预览：

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift run aura-spike inspect \
  --file /tmp/aura-test.cur --preview /tmp/aura-test.png
```

## 2.7 App 原型与颜色偏移修正

`app/` 用 XcodeGen 生成 `AuraCursor.xcodeproj`，SwiftUI `.cur` 导入流程已跑通：

- 拖入或通过文件选择器导入一个或多个 `.cur`；显示文件名、主表示尺寸、热点、全部尺寸和预览。
- 导入内容复制到 `~/Library/Application Support/AuraCursor/library/`，索引保存 SHA-256、元数据和校准热点；源文件不修改。
- 重复内容按哈希识别：单文件导入时提供“保留现有 / 导入副本”，多文件导入默认保留现有并不静默新增。
- 热点校准：在放大的预览上点击设置坐标，保存后写回库；“校准热点…”与“仍要应用（使用中心热点）”并存。
- “应用到系统箭头”复用同一 `CursorEngine`；退出应用或点“恢复系统光标”时恢复快照。
- `--open PATH`（可重复）/ `--apply` 启动参数用于开发验证。
- 端到端验证：应用 32×32 红色测试光标后，截图显示红色中心 + 白色边框；退出后 `aura-spike status` 确认 Arrow 恢复为 17×23、热点 (4,4)、4 个图像表示。
- 校准验证：越界热点条目把 (10,9) 写入库；应用后 `status` 回读 Arrow 为 32×32、热点 (10,9)、1 个图像；重启后从库重新读取仍为 (10,9)。
- 多文件/失败隔离验证：一次导入两个文件均写入库；损坏 `.cur` 显示中文错误、库不新增、应用继续可用。

颜色问题：macOS 15 的 cursor compositor 会把通过 `CGSRegisterCursorWithImages` 注册的 CGImage 的 R/B 通道对调（红色显示为蓝色，白色不变）。换用多种 CGImage 格式、字节序和 alpha 类型都能复现，说明与原始字节布局无关。修正放在 CGS 边界：`CursorEngine.apply` 先把图像画进 `premultipliedLast` 位图上下文并交换 R/B，再注册；预览、快照和恢复仍使用原图。该行为需要在 macOS 26/27 上复核；若 Apple 修复了通道顺序，这层补偿会造成反向偏色。

## 2.8 `.ani` 解析与动画注册

`spike/Sources/AuraCursorCore/AniFile.swift` 实现 IMP-02：

- 校验 RIFF/ACON；递归遍历 LIST（深度 ≤8），接受 32/36 字节 `anih`，`rate`/`seq ` 可出现在 `anih` 前后。
- `icon` 块同时支持内嵌 CUR、内嵌 ICO（改写类型后解析）和裸 DIB；热点优先取 CUR 条目，缺失时回退到第一帧已知热点或图像中心。
- 校验帧数/步数（≤500）、序列越界、rate 长度；帧延迟按 1/60 s 换算；缺 rate 时用 `anih` 默认速率，再缺则 100 ms/帧。
- 非均匀延迟会重采样成统一 tick 时间线（复制帧），限制在 500 帧内；`makeSpriteSheet` 生成每帧宽 ×（帧数 × 高）的垂直 sprite strip，帧 0 位于图像顶部。
- 27 个单元测试通过（14 个 `.cur` + 13 个 `.ani`），覆盖序列重排、默认/回退速率、非均匀重采样、DIB/ICO 热点回退、截断、超限和序列越界；新增断言锁定 strip 顶部为帧 0。

CLI：

```bash
.build/debug/aura-spike inspect --file /tmp/aura.ani --sheet /tmp/aura-sheet.png
.build/debug/aura-spike apply-ani --file /tmp/aura.ani --hidpi --hold 5
```

`--hidpi` 额外注册 2x 表示，与系统动画光标的结构一致。系统等待光标（`com.apple.cursor.4`）回读为 `28×40, frames=15, duration=0.033, images=2`，两张图分别是 `28×600` 与 `56×1200` 的垂直 strip；本实现注册 `64×64, frames=4, images=2`（`64×256` + `128×512`），结构相同。

**动画播放未能在本机视觉确认**：本机通过 UU 远程访问，远程画面只显示第一帧；用 `show-cursor --id 4` 切到系统等待光标后，远程画面里它同样不旋转，说明是远程会话不渲染光标动画，而不是注册参数错误。macOS 自带截图/录屏对动画光标也有已知缺陷：截图会画出整条 sprite sheet，录屏画面损坏（[Mousecape #204](https://github.com/alexzielenski/Mousecape/issues/204)）。因此动画播放需要在物理显示器或支持光标动画的远程协议下复核；当前能确认的是注册结构、回读参数和帧 0 显示均正确。

App 已接入 `.ani`：导入时按内容识别 CUR/ANI；预览用声明帧延迟循环播放；应用时注册 1x+2x strip，动画注册失败则退回第一帧静态图；元数据展示帧数、逐帧延迟、序列、速率来源和热点差异；导入库保存 `.ani` 副本并复用同一套哈希去重与热点校准。

## 3. 阶段性结论

- `CGSGetRegisteredCursorDataSize` + `CGSCopyRegisteredCursorImages` 在 macOS 15 上可用，系统光标可以被回读；这是后续“快照 → 应用 → 恢复”的前提。
- 系统 Arrow 回读为 4 个图像表示（可能是不同倍率/尺寸），注册自定义光标时必须明确选择一套表示，不能假设只有一张图。
- `ArrowS` / `IBeamS` 在 macOS 15 上不存在（`1007`），符合预期；它们是否存在、是否被系统实际使用，必须在 macOS 26/27 上单独测。
- 先查 data size 再 copy 是必要的；直接 copy 在不存在/未注册的键上会失败。
- 仅 `CGSRegisterCursorWithImages` + `CGSSetRegisteredCursor` 时，回读 MATCH 但屏幕不可见；加入 core cursor 重置与刷新序列后，截图确认可见。
- 应用层：Finder/桌面和 Chrome 空白页可见；Preview 图片区显示应用自己的十字光标，说明应用自设 cursor 会覆盖系统 Arrow。
- Swift 版 `selftest` 已复现同一可见闭环：`swift build` 成功，回读 OK，Chrome 截图可见，restore 后状态恢复。
- `.cur` 解析器已完成：14 个单元测试覆盖 1/4/8/24/32 bpp、PNG、多尺寸、热点回退和损坏输入；CLI `inspect` 可导出预览。
- `.ani` 解析器与动画注册已完成：13 个额外测试；RIFF/ACON、序列、速率回退、非均匀重采样、sprite strip、1x+2x 注册均已验证。27 个解析测试全部通过。
- App 原型已完成 `.cur` / `.ani` 导入 → 预览（动画循环）→ 库/去重 → 热点校准 → 应用 → 退出恢复的闭环；文件夹和 ZIP 待补。
- 动画光标的实际播放无法在 UU 远程会话中确认（系统等待光标在远程画面中同样不转）；截图/录屏对动画光标有已知缺陷，需在物理显示器上复核。
- macOS 15 注册的 CGImage 会显示为 R/B 对调；已在 CGS 边界补偿，红色测试光标验证通过。
- macOS 15 上 apply / 回读 / restore 可见性闭环通过；这回答了 15 的 go/no-go 技术问题，但不代表 26/27 也成立。

## 4. 未完成

| 项目 | 状态 | 说明 |
|---|---|---|
| C 版 apply → 回读 → restore | 已完成（macOS 15，Arrow，单帧） | 64×64 测试光标回读 MATCH；restore 后 Arrow 回到原状 |
| Swift 版 selftest | 已完成（macOS 15，Xcode 26.3） | `swift build` 5.39s；回读 OK；Chrome 截图可见；restore 正常 |
| `.cur` 解析器（IMP-01 解析部分） | 已完成 | `AuraCursorCore`；14 个测试通过；支持 1/4/8/24/32 bpp + PNG、多尺寸、热点回退 |
| `.ani` 解析器（IMP-02） | 已完成 | 13 个测试通过；序列/速率/重采样/sprite strip；CLI `inspect` 与 `apply-ani` |
| 动画注册结构 | 已完成（macOS 15） | 回读 `frames=4, images=2`，与系统等待光标结构一致 |
| 动画实际播放 | 本机无法确认 | UU 远程不渲染光标动画（系统等待光标同样不转）；需物理显示器复核 |
| App `.cur` / `.ani` 导入 / 预览 / 应用 | 已完成（macOS 15） | 支持单个/多个文件；库持久化、SHA-256 去重、原子写入、退出恢复；动画预览与静态回退 |
| 热点校准 | 已完成（macOS 15） | 放大预览点击取点；写回库；应用回读热点一致；重启保持 |
| CGS 颜色通道补偿 | 已完成（macOS 15） | 注册前交换 R/B；红色测试光标截图验证；macOS 26/27 需复核 |
| Finder / Preview / Chrome / Figma 可见性 | 部分完成 | Finder/桌面 + Chrome 空白页可见；Preview 图片区使用应用自己的十字光标（预期覆盖）；Figma 未安装 |
| 最小必要刷新步骤 | 未拆分 | 当前完整序列可见；尚未判断 core cursor 重置、dock override、scale 抖动、`CGSSetSystemDefinedCursor(0)` 各自是否必要 |
| 睡眠/唤醒、显示器拔插 | 待执行 | 需要更长的交互测试 |
| macOS 26 / 27 | 未测试 | 本机无其他版本 Mac；计划在 App 有可运行包后租云 Mac 验证，重点测 `ArrowS`/`IBeamS` 与 remove 返回 `1000` |
| QuickTime 录屏 | 未测试 | 记录自定义光标是否进入录像 |

## 5. 工具链

此前本机只有 Command Line Tools，`swiftc` 6.2.0.19.9 与 `MacOSX26.0.sdk` 的模块版本不一致，SwiftPM 无法构建，因此先用 C 探针。

2026-11-22：Xcode 26.3 已安装到 `/Applications/Xcode.app`。App Store 只提供 Xcode 27.2（要求 macOS 26.6），故从 Apple Developer 下载 26.3（支持 macOS 15.6+）。

- `xcodebuild -version`：Xcode 26.3，Build 17C529。
- 用 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift build` 构建成功；首次构建修复了 `copy(key:)` 的 CFArray 元素转换诊断。
- `xcode-select` 仍指向 Command Line Tools；切换到 Xcode 需要 sudo，待执行后 SourceKit/IDE 会使用同一工具链。

## 6. 下一步

1. 切换 `xcode-select` 到 `/Applications/Xcode.app/Contents/Developer`（需要 sudo），让 SourceKit/IDE 与命令行构建使用同一工具链。
2. 在 Figma 和其他设计工具中重复可见性测试；明确应用自设 cursor（如 Preview 十字）会覆盖系统 Arrow 的行为契约。
3. 拆分最小刷新步骤：分别去掉 core cursor 重置、dock override、scale 抖动、`CGSSetSystemDefinedCursor(0)`，找出仍可见的最短序列。
4. 进入文件夹 + `Install.inf`（IMP-03），之后处理 ZIP（IMP-04）；应用层还需补多角色映射和导入反馈。
5. App 有可运行包后，租云 Mac 在 macOS 26/27 上跑同一命令，重点测 `--key com.apple.coregraphics.ArrowS` 与 `remove` 的 `1000` 错误；同时在物理显示器上复核动画播放；不通过则按 PRD 9.11 停止/转向。
