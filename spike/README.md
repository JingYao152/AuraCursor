# AuraCursor CGS Spike

最小可行性探针，用来回答 PRD 9.3 的 go/no-go：私有 CGS 接口能否稳定注册、回读并恢复系统光标。

本机已安装 Xcode 26.3（要求 macOS 15.6+）。`xcode-select` 仍指向 Command Line Tools 时用 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` 构建。已有结果见 [`../docs/spike-cgs-result.md`](../docs/spike-cgs-result.md)。

## 运行 C 探针

```bash
cd spike
clang -O2 -Wall -Wextra -framework ApplicationServices -framework CoreGraphics \
  c/aura_spike.c -o c/aura-spike-c
c/aura-spike-c status
```

`status` 只读，不修改光标。它会读取 `Arrow`、`ArrowS`、`IBeam`、`IBeamS` 的注册信息，验证：
- `CGSGetRegisteredCursorDataSize` / `CGSCopyRegisteredCursorImages` 是否可用；
- 当前系统实际使用哪个键名；
- 图像尺寸、热点、帧数与帧延迟。

## 修改光标

只在虚拟机或独立测试账户中执行。C 探针的 `apply` 会先在内存中快照目标键；快照失败则拒绝执行，并在 hold 结束后恢复。

```bash
# 内置 64x64 红/白/蓝测试图；hold 15 秒后自动恢复
spike/c/aura-spike-c apply --hold 15 --size 64

# 指定其他键（例如 macOS 26/27 的 ArrowS）
spike/c/aura-spike-c apply --key com.apple.coregraphics.ArrowS --hold 10
```

`apply` 现在会在注册前重置 core cursor，并在注册后做 dock override + scale 抖动 + 系统箭头刷新；这是 macOS 15.8.1 上复现可见性的完整序列。

## 命令

| 命令 | 作用 |
|---|---|
| `status` | 只读：列出注册信息 |
| `apply [--key NAME] [--hold SECONDS] [--size PX]` | 快照 → 重置 core cursor → 注册 → 刷新 → 回读 → 恢复 |
| `restore --key NAME` / `remove --key NAME` | 紧急恢复：尝试移除注册，失败时选回系统箭头 |

上表是 C 探针命令；Swift 版命令见下一节。

## Swift 版（安装 Xcode 26.3 后）

```bash
cd spike
swift build
swift run aura-spike selftest --size 64 --hold 15
```

如果 `xcode-select` 仍指向 Command Line Tools，用 `DEVELOPER_DIR` 指定 Xcode：

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift build
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift run aura-spike selftest --size 64 --hold 15
```

`selftest` 生成 64×64 红/白/蓝测试图，执行快照 → 重置 core cursor → 注册 → 刷新 → 回读 → 恢复。也可用 `apply --image PATH --hotspot X,Y` 指定 PNG。

`.cur` / `.ani` 解析器在 `Sources/AuraCursorCore`，可运行单元测试并检查单个文件：

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift run aura-spike inspect \
  --file /path/to/cursor.cur --preview /tmp/aura-cur.png
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift run aura-spike inspect \
  --file /path/to/cursor.ani --sheet /tmp/aura-sheet.png
```

`inspect` 对 `.cur` 打印每个尺寸的宽高/位深/热点/是否需要校准，并导出最大尺寸 PNG；对 `.ani` 打印帧序列、逐帧延迟、速率来源、热点差异，并可导出 sprite sheet。

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift run aura-spike apply-ani \
  --file /path/to/cursor.ani --hidpi --hold 5
```

`apply-ani` 生成 sprite strip 并注册；`--hidpi` 额外注册 2x 表示。`show-cursor --id N` 可切换到系统 core cursor（例如 4 = 等待光标），用于对照动画行为。

当前支持 `.cur` 的 1/4/8/24/32 bpp DIB 与 PNG 条目，以及 `.ani` 的 RIFF/ACON、内嵌 CUR/ICO/DIB 帧；不处理文件夹、ZIP。

SwiftUI App 原型在 `../app`：拖入 `.cur` / `.ani`、动画预览、导入库、哈希去重、热点校准、应用为系统箭头、退出恢复。构建方式见 `../app/README.md`。

macOS 15 会给注册的 CGImage 显示 R/B 对调的颜色；`CursorEngine.apply` 在注册前交换 R/B 补偿，因此 selftest 与 App 应用路径显示正确颜色。预览和快照恢复不交换。

## 已知边界

- App 原型支持单个/多个 `.cur` / `.ani`、导入库、哈希去重和热点校准；文件夹/ZIP 导入、签名、公证尚未实现。
- `AuraCursorCore` 支持单文件 `.cur`（1/4/8/24/32 bpp DIB、PNG 条目、多尺寸、热点越界回退）与 `.ani`（序列、速率回退、非均匀重采样）；27 个单元测试通过。
- 动画注册结构与系统动画光标一致（1x+2x strip），但 UU 远程会话不渲染光标动画（系统等待光标同样不转）；实际播放需在物理显示器上复核。
- macOS 26/27 的 `ArrowS`/`IBeamS` 需要单独用 `--key` 测试；`apply` 一次只处理一个键。
- macOS 26/27 需复核 R/B 补偿是否仍然必要。
- `CGSRemoveRegisteredCursor` 对系统键可能返回 `1000`，`remove` 会回退到系统箭头并打印结果。
