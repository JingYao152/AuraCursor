# cape-scheme-exchange Specification

## Purpose
为 AuraCursor 提供 Mousecape / MaCursor 兼容的 `.cape` 光标方案导入与导出能力，实现安全解析、多倍率与动画转换、校准热点保留及跨生态方案分享。

## Requirements

### Requirement: 安全解析与导入 `.cape` 光标方案
系统 MUST 支持通过拖拽或文件选择器导入标准 `.cape`（Property List）光标方案，在不发起任何网络请求、不修改源文件的前提下完成安全校验并将有效角色入库。

#### Scenario: 导入包含静态多倍率与动画光标的 `.cape` 文件
- **WHEN** 用户拖入或选择包含 `com.apple.coregraphics.Arrow`（1x/2x 静态图）与 `com.apple.coregraphics.Wait`（多帧垂直 sprite sheet）的合法 `.cape` 文件
- **THEN** `CapeParser` 成功解析 `CapeName`、`Author` 与各角色图像及热点，将其编码为标准 `.cur` 与 `.ani` 条目原子入库并展示导入结果报告

#### Scenario: 拒绝损坏、超限或无有效角色的 `.cape` 文件
- **WHEN** 输入非 Property List 数据、超过 50 MB、单帧尺寸超过 1024 px、帧数超过 500 或不包含任何有效光标图像的 `.cape` 文件
- **THEN** 解析器立即返回明确可读的中文错误并拒绝导入，不崩溃、不产生半成品库条目

### Requirement: 导出指针包或已应用方案为标准 `.cape` 文件
应用 MUST 允许用户将本地库中的指针包或当前已应用到系统的全套光标方案导出为标准 Mousecape 兼容的 XML `.cape` 文件，导出数据 MUST 包含用户校准后的最新热点与 1x/2x PNG 表征（含 `.svg` 矢量光标的清晰光栅化切片）。

#### Scenario: 导出已校准与含矢量光标的方案为 `.cape`
- **WHEN** 用户在指针包检查器或菜单中触发导出 `.cape`，并选择保存路径
- **THEN** `CapeExporter` 生成包含 `CapeName`、`HiDPI`、`Version` 与 `Cursors` 字典的合法 XML `.cape` 文件，其中各角色保留校准后热点及 1x/2x PNG 图像，且导出文件可被 `CapeParser` 无损重新导入
