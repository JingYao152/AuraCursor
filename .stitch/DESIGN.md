---
name: AuraCursor Precision Glass Studio
colors:
  primary: "#2F7CF6"
  secondary: "#8B5CF6"
  background_dark: "#121418"
  background_light: "#F5F7FA"
  surface_dark: "#1C2026"
  surface_light: "#FFFFFF"
  text_primary_dark: "#F3F5F8"
  text_primary_light: "#14181F"
  text_secondary: "#8A94A6"
  success: "#22C55E"
  warning: "#F59E0B"
  danger: "#EF4444"
---

# Design System: AuraCursor Precision Glass Studio

## 1. Visual Theme & Atmosphere
AuraCursor embodies a **Precision Native Craft Studio** aesthetic designed for macOS 15 Sequoia and macOS 26+ Liquid Glass. The atmosphere balances tactile optical clarity with disciplined instrument-grade density: translucent layered glass surfaces sit over a calm neutral canvas, keeping full visual focus on the user's cursor specimen inside the Live Cursor Playground. Every chrome element is intentionally quiet so subtle 1px pointer edges, alpha halos, and vector curves stand out crisply in both Light and Dark appearances.

## 2. Color Palette & Roles
- **Optical Cobalt (`#2F7CF6`)** — Primary interactive accent, active role pill, selected segmented state, and primary CTA emphasis.
- **Vector Violet (`#8B5CF6`)** — Dedicated semantic accent for `.svg` vector cursors and 1x/2x/3x multi-scale badges.
- **Obsidian Slate (`#121418`) / Cloud Porcelain (`#F5F7FA`)** — Base window backdrop tone under `.ultraThinMaterial` in Dark / Light mode.
- **Graphite Frosted (`#1C2026`) / Pure Frost (`#FFFFFF`)** — Elevated card and inspector surface base under translucent materials with calibrated hairline borders (`1px`).
- **Signal Emerald (`#22C55E`)** — Active system-applied cursor state, valid hotspot verification, and live stage hover indicator.
- **Calibration Amber (`#F59E0B`)** — Out-of-bounds hotspot warnings, accessibility pointer color conflict alerts, active per-app rule override indicator, and untested OS notices.
- **Crimson Guard (`#EF4444`)** — Engine unavailable state, import errors, and destructive reset/delete actions.
- **Muted Pewter (`#8A94A6`)** — Secondary metadata, byte counts, and non-applicable role labels.

## 3. Typography Rules
- **Primary UI Font**: Apple System Sans (`SF Pro`), preserving native optical sizing and Dynamic Type legibility.
- **Numeric & Coordinate Metrics**: `monospacedDigit()` for all dimensions (`32×32 pt`), hotspot coordinates (`(4, 6)`), frame counts, durations, and cursor scale multipliers (`1.50×`) to eliminate jitter during live inspection.
- **Hierarchy**:
  - **Stage & Empty-State Titles**: `title2` / `title3` bold, tight vertical pairing (`6pt` spacing).
  - **Inspector & Section Headers**: `headline` / `subheadline` semibold, single-line middle truncation for long filenames.
  - **Dense Metadata & Semantic Badges**: `caption` / `caption2` medium with `6pt × 2pt` capsule padding.

## 4. Component Stylings
- **Buttons**: Native macOS 26 `.glass` / `.glassProminent` with graceful macOS 15 `.bordered` / `.borderedProminent` fallback via `auraGlassButtonStyle`; primary CTA always uniquely highlighted per surface.
- **Cards & Containers**: Continuous rounded corners strictly tokenized into 4 tiers — `xs (6pt)` for inline chips, `sm (10pt)` for inputs and compact banners, `md (14pt)` for inspector and preview cards, `lg (18pt)` for the Live Cursor Playground stage and drop overlay.
- **Unified Status Banners (`AuraBannerCard`)**: Consistent `AuraSpacing.md` horizontal / `10pt` vertical padding, `12pt` continuous radius, leading semantic SF Symbol icon, concise body text, right-aligned action buttons, optional dismiss control, and bounded stack height (`maxHeight: 168pt` scroll fallback).
- **Semantic Pills (`AuraBadge`)**: Capsule or 5pt rounded pill with calibrated `14%` tinted fill and crisp foreground label, never relying on color alone when conveying warnings/errors.
- **Modal Sheets (`AuraSheetHeader` & `AuraSectionHeader`)**: Consistent `18–22pt` outer padding over `.auraWindowGlassBackground()`, standardized leading tinted icon badge (`AuraRadius.sm`), title/subtitle pairing, trailing switch/toggle slot, and right-aligned Cancel / Primary CTA footer.
- **Live Status Dots (`AuraStatusDot`)**: 7–8pt semantic dot with optional live glow used in the toolbar status capsule and Live Cursor Playground hover pill.
- **Responsive Inspector (`CursorInspectorBar`)**: Uses `ViewThatFits(in: .horizontal)` so secondary actions tuck into an overflow `Menu` at `780×540` while primary CTAs stay unobstructed.
- **Menu Bar (`MenuBarView`)**: Uses native macOS `MenuBarExtra(.menu)` system menu chrome for zero-latency access to restore, mirror mode, cursor scale, and saved schemes.
- **Inputs & Search**: Compact frosted search bar (`10pt` radius, `.subtle` material) paired with a 3-segment filter control and view-mode toggle.

## 5. Layout Principles
- **Split-View Precision Workbench**: Balanced `NavigationSplitView` (`236–320pt` collapsible sidebar + fluid detail workspace, minimum `780×540pt`).
- **4pt / 8pt Spatial Rhythm**: Standard spacing tokens (`xs: 4`, `sm: 8`, `md: 12`, `lg: 16`, `xl: 24`) replace ad-hoc magic numbers across sidebar, banners, playground stage, and inspector bar.
- **Progressive Disclosure**: Secondary controls (scale presets, left-handed mirror, drop-to-apply, appearance auto-switch, diagnostic export, reset) live cleanly inside organized toolbar menus so the primary workspace remains uncluttered and scannable.
- **Accessibility First**: Full support for `accessibilityReduceTransparency` solid high-contrast fallbacks, keyboard-navigable calibration, and non-color-only status indicators.
