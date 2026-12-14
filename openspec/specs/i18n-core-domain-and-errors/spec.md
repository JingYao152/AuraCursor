# i18n-core-domain-and-errors Specification

## Purpose
为 AuraCursor 核心领域模型（内置入门包、视觉效果预设、应用规则预设、全部 17 个光标角色与辅助功能指针冲突提示）、全部 9 种格式解析器/导入器以及 `AuraSpike/CursorEngine` 建立中英双语（`zh-Hans` / `en`）本地化契约与自动化回归测试边界，确保所有持久化键、二进制资产字节及默认中文上下文向后兼容，且英文态零中文残留、静态红线零命中、不拼接原生 `NSError.localizedDescription`。

## Requirements

### Requirement: Dynamic Bilingual Domain Presets with Stable Persistence Keys
Core domain presets in `BuiltinStarterPacks`, `CursorVisualEffect`, and `AppCursorRulePreset` MUST resolve display text dynamically via computed `static var` properties reading `AuraLocalizationContext.currentLanguage`, while preserving all persistence keys and binary assets byte-for-byte unchanged across language switches.

#### Scenario: Switching language updates built-in starter pack labels without recomputing SVG bytes
- **WHEN** `BuiltinStarterPacks.light`, `BuiltinStarterPacks.dark`, or `BuiltinStarterPacks.all` is accessed under `AuraLocalizationContext.withLanguage(.en)` and `AuraLocalizationContext.withLanguage(.zhHans)`
- **THEN** `schemeName` and `subtitle` reflect the active language with zero Chinese characters in `.en` and zero English fallback in `.zhHans`
- **AND** `id`, `name`, cursor role mappings, and cached `svgData` bytes remain identical across both languages

#### Scenario: Visual effect presets and recommended app rules keep stable persistence keys
- **WHEN** `CursorVisualEffect.tintPresets`, `CursorVisualEffect.stylePresets`, and `AppCursorRulePreset.recommended` are evaluated under `.en` and `.zhHans`
- **THEN** preset display names, subtitles, and categories dynamically follow `AuraLocalizationContext.currentLanguage`
- **AND** every preset's `id`, `hex`, `effect` parameters, `bundleIdentifier`, `appName`, and `defaultMode` remain identical across both languages

### Requirement: Complete Bilingual Core Roles, Action Modes, and Accessibility Conflict Copy
`CursorRole`, `AppRuleActionMode`, `AppCursorRule.actionSummary`, and `AccessibilityPointerConflict.summaryMessage` SHALL provide complete `zh-Hans` and `en` copy through `AuraLocalizationContext`.

#### Scenario: All 17 cursor roles localize consistently in English and Simplified Chinese
- **WHEN** `displayName`, `shortBadgeName`, `applyActionTitle`, and `restoreActionTitle` are read for all 17 `CursorRole.allCases` under `.en` and `.zhHans`
- **THEN** all `.en` strings are non-empty and contain zero CJK characters or Chinese punctuation
- **AND** all `.zhHans` strings preserve exact Simplified Chinese copy with zero English fallback

#### Scenario: App rule action summaries and pointer conflict messages follow active language
- **WHEN** `AppRuleActionMode.displayName`, `AppCursorRule.actionSummary`, and `AccessibilityPointerConflict.summaryMessage` are evaluated under `.en` and `.zhHans`
- **THEN** each returns idiomatic English under `.en` (zero Chinese residue) and Simplified Chinese under `.zhHans`

### Requirement: Complete Bilingual Format Parsers, Importers, and Engine Diagnostics
All 9 cursor format parsers and importers (`CurFile`, `AniFile`, `CapeFile`, `MediaCursorConverter`, `XcursorFile`, `SvgFile`, `InfParser`, `FolderPackImporter`, `ZipArchiveReader`, `ZipPackImporter`) and `AuraSpike/CursorEngine` SHALL return bilingual error messages, warnings, skip reasons, and fallback names through `AuraLocalizationContext`, without interpolating native `NSError.localizedDescription` or introducing static-redline API identifiers.

#### Scenario: Negative parse errors across all 9 formats contain zero cross-language leakage
- **WHEN** malformed or invalid inputs are parsed by `.cur`, `.ani`, `Install.inf`, folder pack, `.zip`, `.cape`, Linux Xcursor, PNG/GIF media converter, and `.svg` parsers under `.en` and `.zhHans`
- **THEN** every thrown `LocalizedError.errorDescription`, import warning, skipped-item reason, and fallback scheme name contains zero Chinese characters under `.en` and readable Simplified Chinese under `.zhHans`
- **AND** no parser or engine error interpolates raw `NSError.localizedDescription`

#### Scenario: CursorEngine compiles across both SwiftPM and Xcode targets without redline violations
- **WHEN** `AuraSpike/CursorEngine.swift` is built under both SwiftPM (`swift build` / `swift test`) and Xcode (`xcodebuild`) and scanned by `./scripts/preflight-release.sh --quick --skip-tests`
- **THEN** both builds succeed without module import conflicts, `SpikeError` conforms to `LocalizedError`, and static redline checks pass with zero hits

### Requirement: Automated Bilingual Regression Coverage and Default Context Compatibility
`LocalizationTests` MUST verify `.en` and `.zhHans` outputs across all core roles, presets, conflict messages, and 9 format negative parse paths while leaving default-context behavior intact for existing tests.

#### Scenario: Full test suite passes with zero regressions
- **WHEN** `swift test --disable-sandbox` is executed in `spike/`
- **THEN** all existing 111 unit tests pass without modification under the default `.zhHans` context
- **AND** all new bilingual assertions in `LocalizationTests` pass under both `.en` and `.zhHans`
