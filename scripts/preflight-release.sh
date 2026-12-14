#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/app"
DIST_DIR="$ROOT_DIR/dist"
CASK_FILE="$ROOT_DIR/packaging/homebrew/auracursor.rb"
WORKFLOWS_DIR="$ROOT_DIR/.github/workflows"
CI_FILE="$WORKFLOWS_DIR/ci.yml"
RELEASE_WORKFLOW_FILE="$WORKFLOWS_DIR/release.yml"
PROJECT_YML="$APP_DIR/project.yml"
INFO_PLIST="$APP_DIR/Info.plist"
ENTITLEMENTS_FILE="$APP_DIR/AuraCursor.entitlements"
README_FILE="$ROOT_DIR/README.md"
README_EN_FILE="$ROOT_DIR/README.en.md"
CHECKLIST_FILE="$ROOT_DIR/docs/release-checklist.md"
SIGNING_DOC_FILE="$ROOT_DIR/docs/signing-and-notarization.md"

QUICK=0
SKIP_TESTS=0

for arg in "$@"; do
  case "$arg" in
    --quick) QUICK=1 ;;
    --skip-tests) SKIP_TESTS=1 ;;
    -h|--help)
      cat <<'USAGE'
Usage: ./scripts/preflight-release.sh [--quick] [--skip-tests]

Offline pre-release verification gate for AuraCursor Public Beta.
Zero network calls, zero third-party dependencies.

Options:
  --quick       Run unit tests, static redline checks, version/Cask/docs checks only
  --skip-tests  Skip running `swift test --disable-sandbox` (when already run by caller/CI)
USAGE
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

pass() {
  echo "[PASS] $1"
}

fail() {
  echo "[FAIL] $1" >&2
  exit 1
}

echo "=== AuraCursor Public Beta Preflight ($( [[ "$QUICK" -eq 1 ]] && echo "quick" || echo "full" )) ==="

# 1. Core unit & corpus regression tests
if [[ "$SKIP_TESTS" -eq 1 ]]; then
  echo "[SKIP] Core unit tests (--skip-tests)"
else
  echo "--> Step 1: Running core unit & corpus regression tests..."
  (cd "$ROOT_DIR/spike" && swift test --disable-sandbox)
  pass "swift test --disable-sandbox"
fi

# 2. Static redline checks (Zero Network API / Zero TCC API / Zero TCC Info.plist & project.yml keys)
echo "--> Step 2: Running offline & zero-TCC static redline checks..."

[[ -d "$ROOT_DIR/app/Sources" ]] || fail "Missing source directory: $ROOT_DIR/app/Sources"
[[ -d "$ROOT_DIR/spike/Sources" ]] || fail "Missing source directory: $ROOT_DIR/spike/Sources"

NETWORK_PATTERN='URLSession|NSURLConnection|NWConnection|CFNetwork|import[[:space:]]+Network|Network\.framework'
TCC_API_PATTERN='CGEvent\.tapCreate|CGEventTap|AXIsProcessTrusted|CGRequestListenEventAccess|NSEvent\.addGlobalMonitorForEvents'
TCC_KEY_PATTERN='NSAccessibilityUsageDescription|NSInputMonitoringUsageDescription|NSAppleEventsUsageDescription|NSScreenCaptureUsageDescription|INFOPLIST_KEY_NS(Accessibility|InputMonitoring|AppleEvents|ScreenCapture)UsageDescription'

scan_swift_sources() {
  local label="$1"
  local pattern="$2"
  local hits=""
  local scanned_count=0
  while IFS= read -r -d '' file; do
    scanned_count=$((scanned_count + 1))
    local file_hits
    file_hits="$(PAT="$pattern" awk '
      /^[[:space:]]*\/\// { next }
      $0 ~ ENVIRON["PAT"] { printf "%s:%d: %s\n", FILENAME, NR, $0 }
    ' "$file")"
    if [[ -n "$file_hits" ]]; then
      hits+="$file_hits"$'\n'
    fi
  done < <(find "$ROOT_DIR/app/Sources" "$ROOT_DIR/spike/Sources" -type f -name '*.swift' -print0)

  (( scanned_count > 0 )) || fail "No Swift source files scanned for $label"

  if [[ -n "$hits" ]]; then
    printf '%s' "$hits" >&2
    fail "Static redline violated ($label)"
  fi
}

scan_swift_sources "Network API" "$NETWORK_PATTERN"
scan_swift_sources "TCC API" "$TCC_API_PATTERN"

if grep -En "$NETWORK_PATTERN|$TCC_KEY_PATTERN" "$INFO_PLIST" "$PROJECT_YML" >/dev/null 2>&1; then
  grep -En "$NETWORK_PATTERN|$TCC_KEY_PATTERN" "$INFO_PLIST" "$PROJECT_YML" >&2
  fail "Static redline violated in Info.plist or project.yml"
fi

[[ -f "$ENTITLEMENTS_FILE" ]] || fail "Missing zero-privilege entitlements file: $ENTITLEMENTS_FILE"
plutil -lint "$ENTITLEMENTS_FILE" >/dev/null || fail "plutil -lint failed for $ENTITLEMENTS_FILE"
/usr/bin/python3 - "$ENTITLEMENTS_FILE" <<'PY' || fail "app/AuraCursor.entitlements must be a strictly empty <dict/> (zero-key whitelist)"
import plistlib, sys
with open(sys.argv[1], "rb") as fh:
    data = plistlib.load(fh)
if not isinstance(data, dict) or len(data) != 0:
    sys.stderr.write(f"Unexpected entitlements keys: {list(data.keys()) if isinstance(data, dict) else type(data).__name__}\n")
    sys.exit(1)
PY
ruby -ryaml -e '
  y = YAML.load_file(ARGV[0])
  ent = y.dig("targets", "AuraCursor", "settings", "base", "CODE_SIGN_ENTITLEMENTS")
  abort("Missing targets.AuraCursor.settings.base.CODE_SIGN_ENTITLEMENTS=AuraCursor.entitlements") unless ent == "AuraCursor.entitlements"
  if y.dig("targets", "AuraCursor", "entitlements")
    abort("Forbidden XcodeGen top-level entitlements: block found in project.yml")
  end
  inject = y.dig("settings", "configs", "Release", "CODE_SIGN_INJECT_BASE_ENTITLEMENTS")
  abort("Release CODE_SIGN_INJECT_BASE_ENTITLEMENTS must be NO/false") unless inject == false || inject.to_s == "NO"
' "$PROJECT_YML" || fail "Entitlements build settings check failed in app/project.yml"
pass "Static redline scan & zero-key entitlements whitelist passed"

# 3. Stage-1 Version & Info.plist placeholder verification
echo "--> Step 3: Checking app/Info.plist placeholders & app/project.yml version values..."

command -v ruby >/dev/null 2>&1 || fail "ruby not found (required for YAML/Cask validation)"

PLIST_SHORT_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO_PLIST")"
PLIST_BUILD_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$INFO_PLIST")"
PLIST_MIN_OS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$INFO_PLIST")"

[[ "$PLIST_SHORT_VER" == '$(MARKETING_VERSION)' ]] || fail "app/Info.plist CFBundleShortVersionString must be \$(MARKETING_VERSION), got: $PLIST_SHORT_VER"
[[ "$PLIST_BUILD_VER" == '$(CURRENT_PROJECT_VERSION)' ]] || fail "app/Info.plist CFBundleVersion must be \$(CURRENT_PROJECT_VERSION), got: $PLIST_BUILD_VER"
[[ "$PLIST_MIN_OS" == '$(MACOSX_DEPLOYMENT_TARGET)' ]] || fail "app/Info.plist LSMinimumSystemVersion must be \$(MACOSX_DEPLOYMENT_TARGET), got: $PLIST_MIN_OS"

eval "$(ruby -ryaml -e '
  y = YAML.load_file(ARGV[0])
  b = y.dig("targets", "AuraCursor", "settings", "base") || {}
  puts "PROJ_VERSION=#{b["MARKETING_VERSION"].to_s.inspect}"
  puts "PROJ_BUILD=#{b["CURRENT_PROJECT_VERSION"].to_s.inspect}"
  puts "PROJ_MIN_OS=#{b["MACOSX_DEPLOYMENT_TARGET"].to_s.inspect}"
' "$PROJECT_YML")"

[[ -n "$PROJ_VERSION" ]] || fail "Unable to parse MARKETING_VERSION from app/project.yml"
[[ -n "$PROJ_BUILD" ]] || fail "Unable to parse CURRENT_PROJECT_VERSION from app/project.yml"
[[ -n "$PROJ_MIN_OS" ]] || fail "Unable to parse MACOSX_DEPLOYMENT_TARGET from app/project.yml"
pass "Version metadata parsed from app/project.yml (v${PROJ_VERSION} b${PROJ_BUILD}, macOS ${PROJ_MIN_OS}+)"

# 4. Homebrew Cask, Workflows & Release Script Config Self-Test
echo "--> Step 4: Checking Homebrew Cask template, GitHub workflows & release.sh config self-test..."
[[ -f "$CI_FILE" ]] || fail "Missing CI workflow: $CI_FILE"
[[ -f "$RELEASE_WORKFLOW_FILE" ]] || fail "Missing Release workflow: $RELEASE_WORKFLOW_FILE"
[[ -f "$CASK_FILE" ]] || fail "Missing Homebrew Cask template: $CASK_FILE"

WORKFLOW_COUNT=0
for wf in "$WORKFLOWS_DIR"/*.yml; do
  [[ -f "$wf" ]] || continue
  WORKFLOW_COUNT=$((WORKFLOW_COUNT + 1))
  ruby -ryaml -e 'YAML.load_file(ARGV[0])' "$wf" || fail "YAML parse failed for $wf"
done
(( WORKFLOW_COUNT >= 2 )) || fail "Expected at least 2 workflow YAML files under $WORKFLOWS_DIR"

ruby -c "$CASK_FILE" >/dev/null || fail "Ruby syntax check failed for $CASK_FILE"

grep -Fq "version \"${PROJ_VERSION},${PROJ_BUILD}\"" "$CASK_FILE" || fail "Cask version does not match app/project.yml (expected version \"${PROJ_VERSION},${PROJ_BUILD}\")"
grep -Fq 'depends_on macos: :sequoia' "$CASK_FILE" || fail "Cask missing depends_on macos: :sequoia"
grep -Eq '^[[:space:]]*livecheck[[:space:]]+do$' "$CASK_FILE" || fail "Cask missing livecheck block"
grep -Fq 'uninstall quit: "com.auracursor.app"' "$CASK_FILE" || fail "Cask missing uninstall quit: \"com.auracursor.app\""

ruby -e '
  content = File.read(ARGV[0])
  m = content.match(/^\s*desc\s+"([^"]+)"/)
  abort("Cask missing desc") unless m
  len = m[1].length
  abort("Cask desc exceeds 80 chars (#{len}): #{m[1]}") if len > 80
' "$CASK_FILE" || fail "Homebrew Cask desc length check failed"

"$ROOT_DIR/scripts/release.sh" --check-config --self-test || fail "scripts/release.sh --check-config --self-test failed"
pass "Homebrew Cask, ${WORKFLOW_COUNT} workflow YAMLs & release.sh self-test passed (${PROJ_VERSION},${PROJ_BUILD})"

# 5. Docs alignment check
echo "--> Step 5: Checking README.md, README.en.md & docs/release-checklist.md alignment..."
STALE_DOC_PATTERN='核心三角色|[Cc]ore[[:space:]]+(three|3)[[:space:]]+roles|[Tt]hree[[:space:]]+core[[:space:]]+roles|(^|[^0-9A-Za-z])[vV]1\.1([^0-9.]|\.[^0-9]|\.$|$)|--no-quarantine'
[[ -f "$SIGNING_DOC_FILE" && -r "$SIGNING_DOC_FILE" ]] || fail "Missing or unreadable signing manual: $SIGNING_DOC_FILE"
if grep -En "$STALE_DOC_PATTERN" "$SIGNING_DOC_FILE" >/dev/null 2>&1; then
  grep -En "$STALE_DOC_PATTERN" "$SIGNING_DOC_FILE" >&2
  fail "Stale documentation phrasing found in $SIGNING_DOC_FILE"
fi
for doc in "$README_FILE" "$README_EN_FILE" "$CHECKLIST_FILE"; do
  [[ -f "$doc" && -r "$doc" ]] || fail "Missing or unreadable documentation file: $doc"
  if grep -En "$STALE_DOC_PATTERN" "$doc" >/dev/null 2>&1; then
    grep -En "$STALE_DOC_PATTERN" "$doc" >&2
    fail "Stale documentation phrasing found in $doc"
  fi
  grep -Fq "scripts/preflight-release.sh" "$doc" || fail "$doc missing scripts/preflight-release.sh reference"
  grep -Fq ".github/workflows/ci.yml" "$doc" || fail "$doc missing .github/workflows/ci.yml reference"
  grep -Fq "packaging/homebrew/auracursor.rb" "$doc" || fail "$doc missing packaging/homebrew/auracursor.rb reference"
  grep -Fq "docs/signing-and-notarization.md" "$doc" || fail "$doc missing docs/signing-and-notarization.md reference"
done
README_HEAD="$(head -n 20 "$README_FILE")"
README_EN_HEAD="$(head -n 20 "$README_EN_FILE")"
grep -Fxq '**简体中文** | [English](README.en.md)' <<< "$README_HEAD" \
  || fail "$README_FILE missing top language switcher (**简体中文** | [English](README.en.md))"
grep -Fxq '[简体中文](README.md) | **English**' <<< "$README_EN_HEAD" \
  || fail "$README_EN_FILE missing top language switcher ([简体中文](README.md) | **English**)"
if grep -RIn 'TBD' "$ROOT_DIR/openspec/specs" >/dev/null 2>&1; then
  grep -RIn 'TBD' "$ROOT_DIR/openspec/specs" >&2
  fail "Placeholder 'TBD' found in openspec/specs/"
fi
pass "README.md, README.en.md, docs/release-checklist.md & OpenSpec specs aligned (zero TBD)"

if [[ "$QUICK" -eq 1 ]]; then
  echo "=== Preflight (quick) PASSED ==="
  exit 0
fi

# 6. Full mode: XcodeGen + Debug build
echo "--> Step 6: Generating Xcode project & building Debug..."
command -v xcodegen >/dev/null 2>&1 || fail "xcodegen not found (install via 'brew install xcodegen')"
DERIVED_DATA="${DERIVED_DATA_PATH:-$DIST_DIR/DerivedData}"
(cd "$APP_DIR" && xcodegen generate)
(cd "$APP_DIR" && xcodebuild -project AuraCursor.xcodeproj -scheme AuraCursor -configuration Debug -derivedDataPath "$DERIVED_DATA" build -quiet)
pass "Debug xcodebuild succeeded"

# 7. Full mode: Unsigned Release archive + Hardened Runtime + Stage-2 Info.plist + SHA-256
echo "--> Step 7: Running unsigned Release archive & verifying Hardened Runtime / Info.plist / SHA-256..."
"$ROOT_DIR/scripts/release.sh" --unsigned --skip-tests

APP_OUT="$DIST_DIR/AuraCursor.app"
[[ -d "$APP_OUT" ]] || fail "Expected archived app bundle at $APP_OUT"

codesign --verify --deep --strict "$APP_OUT" || fail "codesign --verify --deep --strict failed"
CODESIGN_INFO="$(codesign -dvv "$APP_OUT" 2>&1)"
if ! grep -Eq '^CodeDirectory .*flags=0x[0-9a-fA-F]+\([^)]*runtime[^)]*\)' <<< "$CODESIGN_INFO"; then
  printf '%s\n' "$CODESIGN_INFO" >&2
  fail "Hardened Runtime flag not found in CodeDirectory for $APP_OUT"
fi
pass "codesign strict verification & Hardened Runtime flag confirmed"

BUILT_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_OUT/Contents/Info.plist")"
BUILT_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_OUT/Contents/Info.plist")"
BUILT_MIN_OS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$APP_OUT/Contents/Info.plist")"

[[ "$BUILT_VERSION" == "$PROJ_VERSION" && "$BUILT_VERSION" != *'$('* ]] || fail "Expanded CFBundleShortVersionString mismatch: $BUILT_VERSION vs $PROJ_VERSION"
[[ "$BUILT_BUILD" == "$PROJ_BUILD" && "$BUILT_BUILD" != *'$('* ]] || fail "Expanded CFBundleVersion mismatch: $BUILT_BUILD vs $PROJ_BUILD"
[[ "$BUILT_MIN_OS" == "$PROJ_MIN_OS" && "$BUILT_MIN_OS" != *'$('* ]] || fail "Expanded LSMinimumSystemVersion mismatch: $BUILT_MIN_OS vs $PROJ_MIN_OS"
pass "Expanded Info.plist verified (v${BUILT_VERSION} b${BUILT_BUILD}, macOS ${BUILT_MIN_OS}+)"

for lang in zh-Hans en; do
  for tbl in Shell Sheets Controller; do
    STRINGS_OUT="$APP_OUT/Contents/Resources/${lang}.lproj/${tbl}.strings"
    [[ -f "$STRINGS_OUT" ]] || fail "Missing compiled localization table: $STRINGS_OUT"
    plutil -lint "$STRINGS_OUT" >/dev/null || fail "plutil -lint failed for $STRINGS_OUT"
  done
done
pass "Compiled bilingual localization tables verified ({zh-Hans,en}.lproj/{Shell,Sheets,Controller}.strings)"

ZIP_NAME="AuraCursor-${BUILT_VERSION}-b${BUILT_BUILD}-macos.zip"
(cd "$DIST_DIR" && shasum -a 256 -c "${ZIP_NAME}.sha256")
pass "Release archive SHA-256 verified (${ZIP_NAME})"

echo "=== Preflight (full) PASSED ==="
