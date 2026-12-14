# AuraCursor

[![CI](https://github.com/JingYao152/AuraCursor/actions/workflows/ci.yml/badge.svg)](https://github.com/JingYao152/AuraCursor/actions/workflows/ci.yml)
![macOS 15+](https://img.shields.io/badge/macOS-15%20Sequoia%2B-000000?logo=apple)
![Zero Dependencies](https://img.shields.io/badge/dependencies-0-22C55E)
![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)

[简体中文](README.md) | **English**

**Giving your Mac a great custom cursor shouldn't feel like a chore.**

The web is full of gorgeous Windows animated cursor packs (`.cur` / `.ani`), macOS `.cape` themes, Linux Xcursor sets, and fun pixel PNGs or GIFs—yet bringing them to macOS usually means paying for closed-source utilities, clicking through "Accessibility / Input Monitoring" privacy prompts, or even disabling SIP.

**AuraCursor** is a native macOS 15+ cursor studio built with pure SwiftUI, AppKit, and CoreGraphics: **zero third-party dependencies, 100% offline, zero TCC privacy prompts, no SIP disabling, and never modifies your original files**. Drop in a cursor pack, fine-tune it in seconds, and hit one shortcut anytime to snap right back to the macOS defaults.

---

## ✨ What You Can Do

- **Drop in 9 cursor & image formats—no conversion headaches**
  - **Windows packs**: `.cur`, animated `.ani`, full folders with `Install.inf` (auto-detects UTF-8 / UTF-16LE / GB18030 and parses metadata only—never executes scripts), and `.zip` archives (built-in defenses against Zip Slip, symlinks, encrypted archives, and zip bombs).
  - **Cross-platform & image assets**: macOS `.cape` import and export, Linux Xcursor theme import, PNG / GIF conversion to static or animated cursors, and `.svg` vector cursors rendered natively at crisp 1x / 2x / 3x HiDPI scales.
  - **Offline starter packs included**: No cursor pack on hand yet? Import the built-in offline **Light / Dark vector starter packs** in one click to try everything out right away.
- **13 macOS system cursor roles, ready to mix and match**
  - Covers 13 native macOS system roles—Arrow, text I-Beam, pointing Hand, Crosshair, Wait/Busy, Working in Background, Help, Not Allowed, Move, and all four directional resize cursors. Apply a whole pack at once, swap individual roles, or freely rebind any cursor to another role.
- **Pixel-accurate hotspot calibration with Live Cursor Playground**
  - Clicks feeling a few pixels off? Use the built-in **Live Cursor Playground** and visual crosshair grid to nudge the hotspot by `1px` with the arrow keys (hold `Shift` for `10px`) and test accuracy live on target bullseyes. Calibrations are saved in your local library without ever touching the source file.
- **Local non-destructive styling, 6 offline presets & atomic batch effects**
  - Powered by pure CoreGraphics: apply non-destructive **color tinting & soft drop shadows**, flip into **Left-Handed Mirror Mode**, adjust **animation playback speed (`0.5×–2.0×` for `.ani`, multi-frame GIF, and animated Xcursor)**, and export your finished set as a `.cape` file to share.
  - Pick from **6 built-in offline visual style presets** (*Original*, *Cyber Cyan*, *Warm Amber*, *High-Contrast Yellow*, *Vector Violet*, *Obsidian Shadow*) to restyle the selected cursor immediately.
  - Use **Batch Apply** to apply the current tint and shadow atomically across an **entire cursor pack** (groups with ≥2 entries) or **all currently applied system roles**, automatically isolating any active per-app overrides and performing a single final cursor refresh to avoid flicker—complete with one-click batch reset to original colors and **single-step atomic undo** (original files remain untouched).
- **Smart context switching & zero-TCC global hotkeys**
  - **Per-app rules, saved scheme binding & zero-permission local app search**: Configure specific apps to revert to system defaults, swap a single cursor, switch to a pack, or **bind directly to a saved cursor scheme**. Rules activate on app focus and restore your baseline losslessly when you switch away or delete the target scheme. The rules sheet includes **real-time search** (by app name, Bundle ID, bound scheme name, rule action, or preset category) and shallow-scans `/Applications`, `~/Applications`, and `/System/Applications` in the background (up to 2 levels deep, never descending into `.app/Contents/`) to list installed apps automatically—with zero extra permissions and zero network calls.
  - **Light / Dark appearance sync & live Chinese / English UI switching**: Automatically switches between your light and dark cursor schemes whenever macOS toggles appearance, and lets you switch the entire UI and diagnostics language live between **System / 简体中文 / English** from the toolbar or menu bar without restarting the app.
  - **Zero-TCC global hotkeys, direct scheme hotkeys & menu bar quick switcher**: Press `⌘⌥⇧S` to cycle through saved schemes (or jump back to your previous scheme from the menu bar), and hit `⌘⌥⇧R` anytime—even inside a fullscreen game or presentation—to restore macOS default cursors in one second. Both system hotkeys can be customized in-app, and you can assign a dedicated **direct global hotkey** (such as `⌘⌥1`) to any saved scheme. Built-in **bidirectional conflict protection** keeps system and scheme hotkeys mutually exclusive, blocks reserved system shortcuts and automatically rolls back to the previous binding if a shortcut is already claimed by macOS or another app, and preserves non-conflicting scheme bindings when resetting default system hotkeys—all via Carbon `RegisterEventHotKey` and window-scoped local key capture, requiring zero Accessibility or Input Monitoring permissions.

---

## 🚀 Getting Started

### 1. Download & Install
AuraCursor is currently in **Public Beta**. Install via either option:

- **Homebrew Tap (Recommended)**:
  ```bash
  brew tap JingYao152/tap
  brew trust --tap JingYao152/tap
  brew install --cask JingYao152/tap/auracursor
  ```
- **Direct Download**: Grab the archive from [GitHub Releases (`v0.2-b2`)](https://github.com/JingYao152/AuraCursor/releases/tag/v0.2-b2) (full bilingual changelog in [`docs/release-notes-v0.2-b2.md`](docs/release-notes-v0.2-b2.md); Cask template at [`packaging/homebrew/auracursor.rb`](packaging/homebrew/auracursor.rb)), or build from source below.

> **System Requirements**: macOS 15.0 Sequoia or later (verified on Apple Silicon; not distributed on the Mac App Store because it uses private CoreGraphics cursor APIs). If macOS Gatekeeper blocks the currently unnotarized beta build on first launch, drag `AuraCursor.app` into `/Applications` (or install via Homebrew) and run once in Terminal:
> ```bash
> xattr -cr /Applications/AuraCursor.app
> ```

### 2. Three Steps to a New Cursor
1. **Import assets**: Launch AuraCursor and drop in a `.zip`, folder, `.cur`, `.ani`, `.cape`, Xcursor, PNG, GIF, or SVG—or click once to import the built-in offline Light/Dark starter packs.
2. **Test & tweak**: Try the cursor live in the Playground panel on the right, calibrate its hotspot if needed, and optionally apply a visual preset, soft drop shadow, or custom playback speed.
3. **Apply system-wide**: Click **Apply** and it takes effect across macOS immediately. Feel free to close the main window—the menu bar icon stays ready for quick scheme switching, cursor scaling, left-handed mirror mode, and one-click restore.

### 3. Safety Baseline & Fail-Safes
- **100% local & offline**: Zero network requests inside the app. Your library and settings stay strictly inside `~/Library/Application Support/AuraCursor`; checking for updates happens only when you explicitly click **Check for Updates (Current v0.2-b2)…** to open GitHub Releases in your default browser (or run `brew upgrade --cask JingYao152/tap/auracursor`).
- **Zero TCC privacy prompts**: No Accessibility, no Input Monitoring, no Full Disk Access, no disabling SIP, and no `sudo`.
- **Clean exit & crash recovery**: Quitting normally (`⌘Q`) automatically restores macOS default cursors. Even after an unexpected crash or `kill -9`, the very next launch immediately restores system defaults so you are never stuck with a broken pointer; sleep/wake cycles and external display changes are verified automatically as well.
- **Privacy-safe diagnostics**: When reporting a bug, export a **redacted diagnostic bundle (JSON)** from the toolbar or menu bar—your username and local absolute paths are stripped automatically.

### 4. Known Limitations: Screen Recording, Screenshots & Remote Desktop
- **Static custom cursors (`.cur` / single-frame PNG / SVG)**: Verified on macOS 15—native macOS screenshots (such as `screencapture -C`) capture custom static cursors normally. Seeing an app's own crosshair or brush inside its canvas (for example, Preview's image area) is expected behavior when an app overrides the system pointer.
- **Multi-frame animated cursors (`.ani` / animated GIF / animated Xcursor)**: macOS registers animated cursors via a vertical CoreGraphics **sprite strip**. Native macOS screenshots may render the entire vertical sprite strip, and system screen recorders such as QuickTime Player have a known cursor corruption/rendering defect on macOS (see [`docs/spike-cgs-result.md`](docs/spike-cgs-result.md) Section 2.8 and [Mousecape #204](https://github.com/alexzielenski/Mousecape/issues/204); note: QuickTime recording was not separately tested in the local Spike). Local testing also showed that some remote desktop tools do not animate custom cursors and display frame 0 only (matching macOS's own wait cursor behavior).
- **Practical workarounds**:
  1. **Switch to a static scheme before recording or taking screenshots**: Use your **direct scheme hotkey**, `⌘⌥⇧S`, or the menu bar to switch to a **static cursor scheme**, or press `⌘⌥⇧R` to temporarily restore macOS default cursors, then switch back once done.
  2. **Add a Per-App Rule for recording tools**: If you regularly record with QuickTime Player, OBS, or similar apps, search and add them in **Per-App Rules** with "Revert to System Default" or "Apply Saved Scheme" (pointing to a static scheme) so AuraCursor switches automatically when the app is focused and restores afterward.
  3. **Verify animations on a physical display**: Always judge animated cursor playback directly on a physical screen rather than from macOS screenshots or remote desktop streams.

---

## 🛠️ Local Development, Testing & Packaging

Requires **Xcode 16+** and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`):

```bash
# 1. Run core parser, bilingual i18n, security, and redacted-diagnostics unit tests (130 tests)
cd spike
swift test --disable-sandbox

# 2. Generate the Xcode project and build Debug
cd ../app
xcodegen generate
xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug build
```

### Offline Preflight & CI Gate
Before every release, run the offline preflight script locally (unit tests, zero-network / zero-TCC static redline scan, version & Homebrew Cask metadata checks, docs alignment checks, Debug build, and `--unsigned` Release archive with Hardened Runtime & SHA-256 verification):

```bash
# Full pre-release preflight
./scripts/preflight-release.sh

# Quick preflight (unit tests + static redline + metadata/Cask/docs checks)
./scripts/preflight-release.sh --quick
```

Every push and pull request targeting `main` runs the same verification gate automatically on `macos-15` via [`.github/workflows/ci.yml`](.github/workflows/ci.yml).

### Release Packaging & Notarization
```bash
# Verify a local Release archive without a Developer ID certificate
./scripts/release.sh --unsigned

# Read-only check of local Developer ID identities & notarytool profile guidance
./scripts/setup-notary-profile.sh --check --profile auracursor-notary

# Sign with Developer ID and submit for Apple notarization (API Key / Keychain Profile / CI fallback)
DEVELOPER_ID_APP="Developer ID Application: Your Name (TEAMID)" \
APPLE_TEAM_ID="TEAMID" \
NOTARY_PROFILE="auracursor-notary" \
./scripts/release.sh --require-notarization
```

The script outputs `AuraCursor-<VERSION>-b<BUILD>-macos.zip`, `.sha256`, and `release-metadata.json` under `dist/`, and prints a copy-ready `version` / `sha256` snippet for [`packaging/homebrew/auracursor.rb`](packaging/homebrew/auracursor.rb). See [`docs/signing-and-notarization.md`](docs/signing-and-notarization.md) for Developer ID `.p12` export, App Store Connect API Key, GitHub Actions Secrets ([`.github/workflows/release.yml`](.github/workflows/release.yml)), and `JingYao152/homebrew-tap` dispatch setup, and [`docs/release-checklist.md`](docs/release-checklist.md) for the complete manual device-testing checklist.

---

## 🤝 Contributing & License

Issues reporting compatibility quirks with community cursor packs found in the wild (attaching a redacted diagnostic JSON bundle helps a lot!) and pull requests are always welcome.

Licensed under the [GNU General Public License v3.0](LICENSE).
