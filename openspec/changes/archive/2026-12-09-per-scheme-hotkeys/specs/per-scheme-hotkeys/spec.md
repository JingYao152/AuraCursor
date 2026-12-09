## Purpose

为 AuraCursor 的已保存光标方案（`SavedCursorScheme`）提供可选的零权限全局直达快捷键绑定，支持在录制器弹窗中自由绑定、清除与双向冲突保护。

## Requirements

### Requirement: 方案快捷键持久化、覆盖保留与双向唯一性校验
`SavedCursorScheme` MUST 支持可选字段 `hotkey: GlobalHotkeyShortcut?`（默认 `nil`），解码不含该字段的历史 `schemes.json` 时 MUST 自动兼容；同名覆盖保存时 MUST 保留原方案的 `id` 与 `hotkey`；任意方案快捷键在校验时 MUST 与两条系统热键（紧急恢复、循环切方案）及其他所有方案保持**双向**全局互斥，启动加载时 MUST 自动清洗冲突与重复绑定。

#### Scenario: 旧版 schemes.json 加载、同名覆盖与双向冲突拦截
- **WHEN** `JSONDecoder` 解码不含 `hotkey` 字段的历史 `schemes.json`，或同名覆盖已有快捷键的方案，或将系统热键修改为与已绑定方案相同的快捷键
- **THEN** 历史数据解码成功且 `hotkey == nil`；同名覆盖后原 `id` 与 `hotkey` 保持不变；双向冲突校验均失败并返回冲突错误

### Requirement: 动态方案热键注册、删除清理与冲突回滚
`GlobalHotkeyManager` MUST 仅通过 Carbon `RegisterEventHotKey`（单调递增 Carbon ID 映射）动态注册、更新和注销方案直达热键，严禁申请额外系统权限；触发方案热键时 MUST 切换至对应方案，删除方案时 MUST 同步注销其热键，新快捷键被系统占用时 MUST 自动回滚原绑定；处于禁用或录制挂起态时 MUST 延后至恢复后再注册。

#### Scenario: 按下方案直达热键立即切换方案且冲突时回滚
- **WHEN** 用户为方案绑定 `⌘⌥1` 并触发该全局热键，或修改时遇到系统占用冲突
- **THEN** 绑定成功时在前台任意应用中立即切换至该方案；发生系统占用冲突时自动回滚原绑定并提示用户

### Requirement: GlobalHotkeysSheet 方案快捷键录制与清除
`GlobalHotkeysSheet` MUST 复用局部事件监听录制器展示并支持录制/清除各已保存方案的直达快捷键，在 `ScrollView` 中呈现每条方案热键的实时注册状态（含空态提示），并在目标方案被删除时安全中止录制。

#### Scenario: 清除方案快捷键不触发重启残留
- **WHEN** 用户点击某方案行的清除按钮
- **THEN** 该方案 `hotkey` 置为 `nil` 并持久化，Carbon 热键立即注销

## MODIFIED Requirements (from `customizable-global-hotkeys`)

### Requirement: 双向互斥与全局默认恢复语义
修改系统全局热键（紧急恢复、循环切换方案）时 MUST 同时校验不与任意已保存方案的 `hotkey` 冲突；执行“恢复默认系统热键”时 MUST 保留不冲突的方案热键，仅当某方案热键与默认 `⌘⌥⇧R` / `⌘⌥⇧S` 冲突时清空该方案绑定并提示用户。
