#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/app"
DIST_DIR="$ROOT_DIR/dist"
UNSIGNED=0
SKIP_TESTS=0

for arg in "$@"; do
  case "$arg" in
    --unsigned) UNSIGNED=1 ;;
    --skip-tests) SKIP_TESTS=1 ;;
    -h|--help)
      cat <<'USAGE'
Usage: ./scripts/release.sh [--unsigned] [--skip-tests]

Options:
  --unsigned    Build & archive with ad-hoc signing + Hardened Runtime for local/CI verification
  --skip-tests  Skip running `swift test --disable-sandbox` (when already executed by caller/CI)

Environment variables:
  DEVELOPER_ID_APP   (required unless --unsigned) e.g. "Developer ID Application: Your Name (TEAMID)"
  APPLE_TEAM_ID      (required unless --unsigned) 10-character Apple Team ID
  NOTARY_PROFILE     (optional; set to enable Apple notarization & stapling via `xcrun notarytool`)
USAGE
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

mkdir -p "$DIST_DIR"
ARCHIVE_PATH="$DIST_DIR/AuraCursor.xcarchive"
APP_OUT="$DIST_DIR/AuraCursor.app"

if [[ "$SKIP_TESTS" -eq 1 ]]; then
  echo "==> 1/5 Skipping core unit tests (--skip-tests)."
else
  echo "==> 1/5 Running core unit & corpus regression tests..."
  (cd "$ROOT_DIR/spike" && swift test --disable-sandbox)
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "Error: xcodegen not found. Install via 'brew install xcodegen'." >&2
  exit 1
fi

echo "==> 2/5 Generating Xcode project..."
(cd "$APP_DIR" && xcodegen generate)

rm -rf "$ARCHIVE_PATH" "$APP_OUT"

if [[ "$UNSIGNED" -eq 1 ]]; then
  echo "==> 3/5 Archiving Release (unsigned / ad-hoc verification mode)..."
  xcodebuild -project "$APP_DIR/AuraCursor.xcodeproj" \
    -scheme AuraCursor \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    CODE_SIGN_IDENTITY="-" \
    DEVELOPMENT_TEAM="" \
    ENABLE_HARDENED_RUNTIME=YES \
    archive -quiet
else
  : "${DEVELOPER_ID_APP:?Set DEVELOPER_ID_APP or run with --unsigned}"
  : "${APPLE_TEAM_ID:?Set APPLE_TEAM_ID or run with --unsigned}"
  echo "==> 3/5 Archiving Release with Developer ID signing + Hardened Runtime..."
  xcodebuild -project "$APP_DIR/AuraCursor.xcodeproj" \
    -scheme AuraCursor \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    CODE_SIGN_IDENTITY="$DEVELOPER_ID_APP" \
    DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
    ENABLE_HARDENED_RUNTIME=YES \
    OTHER_CODE_SIGN_FLAGS="--timestamp" \
    archive -quiet
fi

ditto "$ARCHIVE_PATH/Products/Applications/AuraCursor.app" "$APP_OUT"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_OUT/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_OUT/Contents/Info.plist")"
ZIP_NAME="AuraCursor-${VERSION}-b${BUILD}-macos.zip"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"

echo "==> 4/5 Verifying code signature & packaging $ZIP_NAME..."
codesign --verify --deep --strict "$APP_OUT"
rm -f "$ZIP_PATH" "$ZIP_PATH.sha256"
ditto -c -k --sequesterRsrc --keepParent "$APP_OUT" "$ZIP_PATH"

if [[ "$UNSIGNED" -eq 0 && -n "${NOTARY_PROFILE:-}" ]]; then
  echo "==> 5/5 Submitting to Apple notarization & stapling..."
  xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP_OUT"
  rm -f "$ZIP_PATH"
  ditto -c -k --sequesterRsrc --keepParent "$APP_OUT" "$ZIP_PATH"
  spctl --assess --type execute --verbose "$APP_OUT"
else
  echo "==> 5/5 Skipping notarization (--unsigned or NOTARY_PROFILE unset)."
fi

(cd "$DIST_DIR" && shasum -a 256 "$ZIP_NAME" > "$ZIP_NAME.sha256")
SHA256="$(awk '{print $1}' "$ZIP_PATH.sha256")"

echo "Release artifact ready:"
echo "  $ZIP_PATH"
echo "  $ZIP_PATH.sha256"
echo ""
echo "Homebrew Cask snippet (packaging/homebrew/auracursor.rb):"
echo "  version \"${VERSION},${BUILD}\""
echo "  sha256 \"${SHA256}\""
echo "  # Release tag convention: v${VERSION}-b${BUILD}"
