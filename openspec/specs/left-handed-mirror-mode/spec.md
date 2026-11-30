# left-handed-mirror-mode Specification

## Purpose
为左撇子 macOS 用户提供零破坏性的全局水平镜像模式，在渲染与 CGS 注册边界仅对左右手方向性角色自动翻转光标图像（含 1x/2x/3x 多倍率与多帧动画）并按逻辑宽度精确重算点击热点坐标，同时保持原始库文件、校准数据与 `.cape` 导出源坐标系不变。

## Requirements

### Requirement: 方向性角色的水平镜像与逻辑热点重算
核心变换层 MUST 对启用镜像的角色提供无损水平镜像翻转（涵盖单图、1x/2x/3x 多倍率切片与垂直多帧 sprite sheet），并按逻辑宽度 `mirroredX = clamp(logicalWidth - 1 - hotspot.x, 0, logicalWidth - 1)` 精确计算镜像后热点坐标；对角线调整角色（`sizeNWSE` / `sizeNESW`）与对称角色 MUST 不被水平翻转，避免窗口缩放指示方向反转。

#### Scenario: 水平镜像非对称方向性光标并验证热点与多帧顺序
- **WHEN** 对一张逻辑宽 32 pt、热点位于 `(4, 6)` 的 `.arrow` 静态图或 3 帧垂直 sprite sheet（32×96）执行水平镜像
- **THEN** 镜像后宽仍为 32 px、每帧原左上像素移动至右上对称位置、帧序与 Alpha 通道保持不变，镜像热点精确计算为 `(27, 6)`

#### Scenario: 对角线调整与对称角色不被错误翻转
- **WHEN** 开启左撇子镜像模式并应用包含 `.arrow`、`.hand`、`.sizeNWSE` 与 `.sizeNESW` 的指针包
- **THEN** `.arrow` 与 `.hand` 自动水平镜像并重算热点，而 `.sizeNWSE` 与 `.sizeNESW` 保持原始方向与原始热点

### Requirement: 左撇子模式持久化、试玩刷新与覆盖态隔离
应用 MUST 通过向后兼容解码持久化 `isLeftHandedMode`（默认关闭），在工具栏与菜单栏提供快捷开关；切换开关时，MUST 刷新 `CursorPlaygroundView`（含中心热点光标与放大镜准星），并以 `allowSnapshotCreation: false` 重新注册当前已应用的方向性角色，且若当前处于按应用规则临时覆盖态，MUST 不改写 `baselineEntriesByRole`、`sessionState` 或清空 `activeAppRule`。

#### Scenario: 运行时开启左撇子模式且保持原始库与临时覆盖态隔离
- **WHEN** 用户在已应用自定义箭头与手型光标（含按应用规则临时切换态）时开启“左撇子镜像模式”
- **THEN** 当前生效的方向性角色立即以镜像外观和重算热点重新注册到 CGS，试玩舞台同步更新，本地库原始文件、校准值及基准/规则隔离状态均不被破坏
