# full-format-corpus-and-notices Specification

## Purpose

将 AuraCursor 的自动化语料回归门禁从 4 种基础形态扩展至全部 9 种输入格式与跨格式安全边界，同时补齐首次启动/可回看知情说明中的录屏与多屏表现提示，以及菜单栏已保存方案列表的直达热键提示。

## Requirements

### Requirement: 全 9 种输入格式正向语料与无损往返回归
自动化语料回归测试套件 MUST 在既有 `.cur`、`.ani`、`Install.inf` 文件夹与 `.zip` 4 种形态 20 样本基线之上，完整覆盖全部 9 种输入格式：`.cur`、`.ani`、含 GB18030 中文编码的 `Install.inf` 文件夹包、含矢量包的 `.zip`、`.cape` 多角色多倍率方案（含导出/导入无损往返）、Linux Xcursor（静态多尺寸、多帧动画与完整主题目录包）、PNG、单帧及多帧 GIF、以及 SVG（1x/2x/3x 矢量渲染）。每个有效样本执行后 MUST 断言原始源文件 SHA-256 哈希 100% 不变，且 ZIP 解压临时目录零泄漏。

#### Scenario: `.cape` 多角色多倍率方案导出再导入无损往返
- **WHEN** 导出包含静态 1x/2x 多倍率与多帧动画角色的 `.cape` 方案至磁盘，再经 `CapeParser.parse` 解析并二次导出重解析
- **THEN** 方案名称、作者、角色映射、热点坐标、多倍率尺寸、动画帧数、延迟与代表像素保持一致，且磁盘源文件 SHA-256 哈希完全不变

#### Scenario: Linux Xcursor 主题包、PNG/GIF 媒体、SVG 多倍矢量与 GB18030 INF 文件夹批量回归
- **WHEN** 运行全 9 格式语料回归测试，依次导入静态与动画 Xcursor 主题包、多规格 PNG 与多帧 GIF、1x/2x/3x 矢量 SVG 及 SVG ZIP 包、以及 GB18030 中文编码 `Install.inf` 文件夹包
- **THEN** 所有有效样本 100% 通过解析/渲染断言，GB18030 中文方案名无乱码，SVG 输出精确 1x/2x/3x 非空图像，全部源文件 SHA-256 不变且无临时目录残留

### Requirement: 跨格式负向安全边界与可读中文错误门禁
自动化负向语料套件 MUST 覆盖全部 9 种输入格式的畸形数据、尺寸/帧数/条目/体积/嵌套超限、路径穿越与外部/循环符号链接、重叠 TOC 区间、损坏动画帧、高压缩比 Zip Bomb 及不安全 SVG 内容（XXE、`<script>`、外链、`<foreignObject>`）。所有负向样本 MUST 被安全拒绝或跳过，不崩溃、不向目标目录外写入文件、源文件 SHA-256 100% 不变、临时目录零泄漏，且抛出的错误或跳过原因 MUST 为可读中文提示。

#### Scenario: 跨格式畸形、超限、路径穿越与损坏帧全部安全拒绝并输出中文提示
- **WHEN** 依次向各格式解析器输入截断或伪造文件、损坏 ANI 帧、超限尺寸/帧数/体积样本、Zip Slip 与高压缩比 Zip Bomb、INF/Xcursor 外部及循环符号链接、重叠 TOC Xcursor、异常 `.cape` 条目与含 XXE/`<script>` 的 SVG
- **THEN** 所有负向输入均抛出可读中文错误或记录可读中文跳过原因，宿主无越界写出，所有源文件 SHA-256 不变，且测试前后临时目录中不残留任何 `AuraCursor-zip-*` 目录

### Requirement: 知情说明补充录屏与多屏表现提示
`FirstLaunchDisclosureView` MUST 复用 `AuraDesignTokens` 补充“录屏与多屏表现说明”条目，简明说明 QuickTime 等系统截图/录屏工具合成动态光标时可能显示为多帧拼接静图或回退为系统默认指针的原生限制，以及跨不同 DPI 显示器的缩放重采样表现，并给出录屏、演示或外接投影前一键恢复系统默认光标的建议，同时保持无障碍组合语义、自适应小屏/大字号防裁剪，且不触发发布前静态红线。

#### Scenario: 首次启动或重新查阅知情说明可见录屏与多屏建议
- **WHEN** 用户在首次启动或通过工具栏重新打开 `FirstLaunchDisclosureView`
- **THEN** 弹窗在既有说明外清晰展示“录屏与多屏表现说明”条目，涵盖 QuickTime 等系统录屏对动态光标的渲染限制及一键恢复建议，整体样式与 `AuraDesignTokens` 一致且通过静态红线检查

### Requirement: 菜单栏已保存方案列表展示直达热键提示
在 `MenuBarView` 的已保存方案切换列表中，当全局热键总开关（`controller.preferences.globalHotkeysEnabled`）开启且某套 `SavedCursorScheme` 已绑定直达 `hotkey` 时，界面 MUST 在不破坏原生 `MenuBarExtra(.menu)` 紧凑布局的前提下展示该方案的 `hotkey.displayString` 提示；仅当该热键在 `controller.hotkeyRegistrationResult.schemeRegistered` 中明确记录为注册失败（`== false`）时 MUST 如实标注“热键冲突”，避免将未同步或暂停态误报为冲突；当全局热键总开关关闭或方案未绑定热键时，MUST 保持原有紧凑方案名称与角色数展示。

#### Scenario: 全局热键开启时菜单栏方案列表展示直达热键并在关闭时隐藏
- **WHEN** 用户在 `MenuBarView` 打开“切换已保存方案”子菜单，且全局热键总开关处于开启状态
- **THEN** 已绑定直达热键的方案项展示 `hotkey.displayString`（明确注册冲突时标注“热键冲突”），未绑定方案保持原有展示；当用户关闭全局热键总开关后，所有方案项均不再显示直达热键提示
