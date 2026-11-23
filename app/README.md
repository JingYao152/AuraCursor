# AuraCursor App（原型）

最小 SwiftUI 界面：拖入一个或多个 `.cur` / `.ani`，查看尺寸/帧/热点/预览，校准热点，应用为系统箭头并恢复。导入内容会复制到本地库，按 SHA-256 去重。

## 生成与构建

```bash
brew install xcodegen
cd app
xcodegen generate
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug \
  -derivedDataPath build build
open build/Build/Products/Debug/AuraCursor.app
```

如果 `xcode-select` 已指向 Xcode，可省略 `DEVELOPER_DIR`。

## 测试导入

应用启动后拖入 `.cur` / `.ani`，或点击“或选择 .cur / .ani 文件…”。也可直接启动并预加载多个文件：

```bash
build/Build/Products/Debug/AuraCursor.app/Contents/MacOS/AuraCursor \
  --open /tmp/aura-test.cur --open /tmp/aura-animated.ani
```

启动时直接应用第一个成功导入的条目（用于开发验证，退出应用会恢复）：

```bash
build/Build/Products/Debug/AuraCursor.app/Contents/MacOS/AuraCursor \
  --open /tmp/aura-test.cur --apply
```

导入库位于 `~/Library/Application Support/AuraCursor/library/`：

- `library.json` 保存条目元数据、内容哈希和校准后的热点。
- 每个条目保存为 `<UUID>.cur` 或 `<UUID>.ani` 副本，不修改用户源文件。
- 重复内容默认保留现有条目；单文件导入时可选择“导入副本”。
- 删除该目录即可重置库（不影响系统光标）。

`.ani` 在预览区按声明帧延迟循环播放；应用时注册 1x+2x sprite strip。若动画注册失败，会退回第一帧静态应用并在界面显示原因。当前仍无法在 UU 远程会话中看到光标动画（系统等待光标同样不旋转），动画播放需在物理显示器上确认。

热点校准：选中条目后点“校准热点…”，在放大的预览上点击目标位置，保存后会写回库并用于后续应用。越界热点的条目会优先显示校准按钮，也允许用户明确选择“仍要应用（使用中心热点）”。

## 当前边界

- 支持 `.cur`（1/4/8/24/32 bpp DIB、PNG 条目）与 `.ani`（RIFF/ACON、内嵌 CUR/ICO/DIB）；文件夹和 ZIP 尚未接入。
- 只应用 Normal Select（系统 Arrow）；其他角色映射未实现。
- 动画预览按文件声明的逐帧延迟播放；实际应用会把非均匀延迟重采样为统一帧时长。
- 热点校准对动画取第一帧图像；同一动画的所有帧共用该热点。
- macOS 15 的 CGS 会把注册图像显示为 R/B 对调；`CursorEngine.apply` 在注册前补偿，预览仍显示原色。
- 应用后退出/关闭窗口会尝试恢复系统箭头；强制退出/崩溃的恢复链路待补。
- 需要 macOS 15+；私有 CGS API，无签名/公证。
