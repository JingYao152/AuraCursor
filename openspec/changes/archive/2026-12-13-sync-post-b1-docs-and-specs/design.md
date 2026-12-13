# Design: Post-`v0.1-b1` 文档对齐、规格修复与 `v0.1-b2` Release Notes

## 1. 事实真相核对基线

所有对外文案、菜单名称、持久化路径与行为断言均以 `main`（`23fd759`）代码实现及已归档 OpenSpec 为唯一真相源：
- **自定义全局快捷键 & 方案级直达快捷键**（`UserPreferences.swift`、`GlobalHotkeyManager.swift`、`GlobalHotkeysSheet.swift`、`CursorController+Preferences.swift`）：
  - 系统热键默认 `⌘⌥⇧R`（紧急恢复系统默认光标）与 `⌘⌥⇧S`（循环切换已保存方案）；
  - `SavedCursorScheme.hotkey` 可选持久化至 `schemes.json`，与历史数据向后兼容，同名覆盖保留原 `id` 与 `hotkey`；
  - 系统热键与所有方案热键之间执行双向全局唯一性校验；基于 Carbon `RegisterEventHotKey` 与窗口内局部 `NSEvent.addLocalMonitorForEvents` 录制，零 TCC 权限；系统占用冲突自动回滚；「恢复默认系统热键」仅清空与 `⌘⌥⇧R` / `⌘⌥⇧S` 冲突的方案绑定并保留其余方案绑定。
- **离线视觉风格预设 & 原子批量调色/单步撤销**（`CursorVisualEffect.swift`、`CursorInspectorBar.swift`、`CursorLibrary.swift`、`CursorController+Preferences.swift`）：
  - 6 套内置离线风格预设：`还原原色`、`赛博青光`、`暖琥珀`、`护眼高对比黄`、`矢量柔光紫`、`曜石投影`；点击风格预设仅修改当前选中光标；
  - `批量应用` 菜单提供整套指针包（组内 ≥2 项）与全部已应用系统角色的批量应用及批量还原原色，以及「撤销上次批量调色」（经 `CursorLibrary.updateVisualEffects(_:)` 单次原子写盘恢复）；
  - 批量操作前对受影响的已应用角色执行 `makeImportedCursor` 预检，尊重 `hasActiveAppRuleOverride`（不覆盖被按应用规则接管的角色），末尾仅触发单次 `engine.refreshCursor()`，不修改原始源文件，也不将未应用条目自动绑定到系统角色。
- **按应用规则绑定方案 & 零权限本地应用搜索**（`AppCursorRule.swift`、`AppRulesSheet.swift`、`CursorController+AppRules.swift`）：
  - `AppRuleActionMode` 新增 `.applyScheme`（「切换为已保存方案」），`AppCursorRule.targetSchemeID` 向后兼容解码旧版 `app-rules.json`；
  - 切入匹配应用前先校验方案及可应用条目有效性，离开应用或删除目标方案时立即无损还原基线；方案缺失时展示告警徽章与一键重绑按钮；
  - `AppRulesSheet` 顶部提供实时搜索框（匹配应用名、Bundle ID、已绑定方案名、规则动作及预设分类），后台 `Task.detached` 浅层扫描 `/Applications`、`~/Applications`、`/System/Applications`（最多 2 层、不深入 `.app/Contents/`）并按 Bundle ID 去重，零网络、零额外权限。
- **录屏 / 截图与远程桌面表现**（`docs/spike-cgs-result.md` 2.3 / 2.8 / 4 节）：
  - 静态自定义光标在 macOS 15 截图（`screencapture -C`）中可正常捕获；
  - 多帧动画光标以垂直 sprite strip 注册至 CGS，macOS 系统截图可能截出整条垂直序列图，QuickTime 等系统录屏存在已知画面损坏/异常问题（参照 Mousecape #204），部分远程桌面会话仅显示第 0 帧；
  - 排查建议仅依托已落地的静态方案切换、全局紧急还原热键与按应用自动规则。

## 2. Preflight 门禁与并行边界约束

- `scripts/preflight-release.sh` 第 5 步对 `README.md` 与 `docs/release-checklist.md` 强制执行两类检查：
  1. 禁用词正则：`核心三角色|v1\.1 支持|v1\.1`（两份文件均不得出现任何命中）；
  2. 必需路径引用：`scripts/preflight-release.sh`、`.github/workflows/ci.yml`、`packaging/homebrew/auracursor.rb`。
- 本变更严格限定在独占文件集合内，不修改 `app/**`、`spike/**`、`scripts/**`、`packaging/**`，避免与并行分支产生合并冲突。

## 3. OpenSpec 归档策略

- `openspec/specs/track-ab-review-hardening/spec.md` 仅需补齐 `## Purpose` 段落，直接就地更新并校验全仓 `openspec/specs/` 零 `TBD`；
- `openspec/specs/public-beta-release-engineering/spec.md` 通过本变更的增量规格（`specs/public-beta-release-engineering/spec.md`）更新，在完成 preflight 验证与独立只读审查后执行归档。
