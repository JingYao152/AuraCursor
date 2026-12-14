#!/usr/bin/env bash
set -euo pipefail

SCRIPT_PATH="$0"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/app"
DIST_DIR="$ROOT_DIR/dist"
UNSIGNED=0
SKIP_TESTS=0
REQUIRE_NOTARIZATION=0
CHECK_CONFIG=0
SELF_TEST=0

for arg in "$@"; do
  case "$arg" in
    --unsigned) UNSIGNED=1 ;;
    --skip-tests) SKIP_TESTS=1 ;;
    --require-notarization) REQUIRE_NOTARIZATION=1 ;;
    --check-config) CHECK_CONFIG=1 ;;
    --self-test) SELF_TEST=1 ;;
    -h|--help)
      cat <<'USAGE'
Usage: ./scripts/release.sh [OPTIONS]

Options:
  --unsigned              Build & archive with ad-hoc signing + Hardened Runtime (local/CI verification)
  --skip-tests            Skip running `swift test --disable-sandbox` (when already executed by caller/CI)
  --require-notarization  Fail fast if --unsigned is set or no valid Apple notarization credentials are configured
  --check-config          Offline config & credential routing check (zero build, zero network, zero secret echo)
  --self-test             Run offline self-test suite across all routing & error branches (use with --check-config)
  -h, --help              Show this help message

Signing environment variables (required unless --unsigned):
  DEVELOPER_ID_APP        e.g. "Developer ID Application: Your Name (TEAMID)"
  APPLE_TEAM_ID           10-character Apple Developer Team ID

Notarization credential routing (in priority order, when not --unsigned):
  1. App Store Connect API Key (CI preferred):
     APPLE_API_KEY_ID + APPLE_API_ISSUER_ID + (APPLE_API_KEY_PATH or APPLE_API_KEY_P8_BASE64)
  2. Local Keychain Profile (maintainer preferred):
     NOTARY_PROFILE
  3. Apple ID Fallback (isolated CI only):
     APPLE_ID + APPLE_TEAM_ID + APPLE_APP_SPECIFIC_PASSWORD

Optional build environment variables:
  DERIVED_DATA_PATH       Custom xcodebuild -derivedDataPath (defaults to dist/DerivedData)
USAGE
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

if [[ "$SELF_TEST" -eq 1 && "$CHECK_CONFIG" -eq 0 ]]; then
  echo "Error: --self-test must be used together with --check-config." >&2
  exit 1
fi

TEMP_PATHS=()
cleanup_temp_paths() {
  local p
  for p in "${TEMP_PATHS[@]:-}"; do
    if [[ -n "$p" && -e "$p" ]]; then
      rm -rf "$p"
    fi
  done
}
trap cleanup_temp_paths EXIT

make_temp_dir() {
  local dir
  dir="$(mktemp -d "${TMPDIR:-/tmp}/auracursor-release.XXXXXX")"
  chmod 700 "$dir"
  TEMP_PATHS+=("$dir")
  printf '%s' "$dir"
}

validate_base64_p8() {
  /usr/bin/python3 - <<'PY'
import base64, os, sys
raw = os.environ.get("APPLE_API_KEY_P8_BASE64", "")
cleaned = "".join(raw.split())
if not cleaned:
    sys.exit(1)
try:
    decoded = base64.b64decode(cleaned, validate=True)
except Exception:
    sys.exit(1)
if not decoded:
    sys.exit(1)
PY
}

decode_base64_p8_to_temp() {
  local out_path="$1"
  /usr/bin/python3 - "$out_path" <<'PY'
import base64, os, sys
dest = sys.argv[1]
raw = os.environ.get("APPLE_API_KEY_P8_BASE64", "")
cleaned = "".join(raw.split())
if not cleaned:
    sys.stderr.write("Error: APPLE_API_KEY_P8_BASE64 is empty.\n")
    sys.exit(1)
try:
    decoded = base64.b64decode(cleaned, validate=True)
except Exception:
    sys.stderr.write("Error: APPLE_API_KEY_P8_BASE64 is not valid Base64.\n")
    sys.exit(1)
if not decoded:
    sys.stderr.write("Error: APPLE_API_KEY_P8_BASE64 decoded to empty content.\n")
    sys.exit(1)
fd = os.open(dest, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
try:
    os.write(fd, decoded)
finally:
    os.close(fd)
PY
}

SIGNING_MODE=""
NOTARY_MODE="none"

resolve_config() {
  if [[ "$UNSIGNED" -eq 1 ]]; then
    if [[ "$REQUIRE_NOTARIZATION" -eq 1 ]]; then
      echo "Error: --require-notarization cannot be combined with --unsigned." >&2
      return 1
    fi
    SIGNING_MODE="unsigned"
    NOTARY_MODE="none"
    return 0
  fi

  if [[ -z "${DEVELOPER_ID_APP:-}" || -z "${APPLE_TEAM_ID:-}" ]]; then
    echo "Error: DEVELOPER_ID_APP and APPLE_TEAM_ID are required unless --unsigned is passed." >&2
    return 1
  fi

  local has_api_any=0
  if [[ -n "${APPLE_API_KEY_ID:-}" || -n "${APPLE_API_ISSUER_ID:-}" || -n "${APPLE_API_KEY_PATH:-}" || -n "${APPLE_API_KEY_P8_BASE64:-}" ]]; then
    has_api_any=1
  fi

  local has_apple_id_any=0
  if [[ -n "${APPLE_ID:-}" || -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]]; then
    has_apple_id_any=1
  fi

  # Validate API Key family completeness if any field is set
  local api_valid=0
  if [[ "$has_api_any" -eq 1 ]]; then
    if [[ -z "${APPLE_API_KEY_ID:-}" || -z "${APPLE_API_ISSUER_ID:-}" ]]; then
      echo "Error: Incomplete App Store Connect API Key configuration (APPLE_API_KEY_ID and APPLE_API_ISSUER_ID are both required)." >&2
      return 1
    fi
    if [[ -z "${APPLE_API_KEY_PATH:-}" && -z "${APPLE_API_KEY_P8_BASE64:-}" ]]; then
      echo "Error: Incomplete App Store Connect API Key configuration (set APPLE_API_KEY_PATH or APPLE_API_KEY_P8_BASE64)." >&2
      return 1
    fi
    if [[ -n "${APPLE_API_KEY_PATH:-}" ]]; then
      if [[ ! -f "${APPLE_API_KEY_PATH}" || ! -r "${APPLE_API_KEY_PATH}" ]]; then
        echo "Error: APPLE_API_KEY_PATH does not point to a readable file." >&2
        return 1
      fi
    else
      if ! validate_base64_p8; then
        echo "Error: APPLE_API_KEY_P8_BASE64 is not valid Base64." >&2
        return 1
      fi
    fi
    api_valid=1
  fi

  # Validate Apple ID family completeness if any field is set
  local apple_id_valid=0
  if [[ "$has_apple_id_any" -eq 1 ]]; then
    if [[ -z "${APPLE_ID:-}" || -z "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]]; then
      echo "Error: Incomplete Apple ID notarization configuration (APPLE_ID and APPLE_APP_SPECIFIC_PASSWORD are both required)." >&2
      return 1
    fi
    apple_id_valid=1
  fi

  if [[ "$api_valid" -eq 1 ]]; then
    SIGNING_MODE="notarized-api-key"
    NOTARY_MODE="api-key"
  elif [[ -n "${NOTARY_PROFILE:-}" ]]; then
    SIGNING_MODE="notarized-profile"
    NOTARY_MODE="profile"
  elif [[ "$apple_id_valid" -eq 1 ]]; then
    SIGNING_MODE="notarized-apple-id"
    NOTARY_MODE="apple-id"
  else
    SIGNING_MODE="developer-id-unnotarized"
    NOTARY_MODE="none"
  fi

  if [[ "$REQUIRE_NOTARIZATION" -eq 1 && "$NOTARY_MODE" == "none" ]]; then
    echo "Error: --require-notarization specified, but no valid notarization credentials were configured." >&2
    return 1
  fi

  return 0
}

run_self_test() {
  local tmp_dir tmp_p8
  tmp_dir="$(make_temp_dir)"
  tmp_p8="${tmp_dir}/selftest.p8"
  chmod 600 "$tmp_p8" 2>/dev/null || true
  (umask 077 && printf 'DUMMY_KEY_CONTENT\n' > "$tmp_p8")

  local dummy_b64="RFVNTVlfUEVNX0tFWV9GT1JfU0VMRl9URVNU"
  local dummy_pw="SENSITIVE_DUMMY_APP_PW_999"
  local passed=0

  run_case_expect_ok() {
    local name="$1"
    local expected_mode="$2"
    local extra_flags="$3"
    shift 3
    local out
    # shellcheck disable=SC2086
    if ! out="$(env -i PATH="$PATH" "$@" "$SCRIPT_PATH" --check-config $extra_flags 2>&1)"; then
      echo "[SELF-TEST FAIL] $name: expected exit 0, got non-zero. Output: $out" >&2
      return 1
    fi
    if [[ "$out" != *"mode=${expected_mode}"* ]]; then
      echo "[SELF-TEST FAIL] $name: expected mode=${expected_mode}, got: $out" >&2
      return 1
    fi
    if [[ "$out" == *"$dummy_b64"* || "$out" == *"$dummy_pw"* ]]; then
      echo "[SELF-TEST FAIL] $name: secret leaked in output!" >&2
      return 1
    fi
    passed=$((passed + 1))
  }

  run_case_expect_fail() {
    local name="$1"
    local extra_flags="$2"
    shift 2
    local out
    # shellcheck disable=SC2086
    if out="$(env -i PATH="$PATH" "$@" "$SCRIPT_PATH" --check-config $extra_flags 2>&1)"; then
      echo "[SELF-TEST FAIL] $name: expected non-zero exit, got 0. Output: $out" >&2
      return 1
    fi
    if [[ "$out" == *"$dummy_b64"* || "$out" == *"$dummy_pw"* ]]; then
      echo "[SELF-TEST FAIL] $name: secret leaked in error output!" >&2
      return 1
    fi
    passed=$((passed + 1))
  }

  run_case_expect_ok "1. unsigned" "unsigned" "--unsigned"
  run_case_expect_ok "2. developer-id-unnotarized" "developer-id-unnotarized" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456"
  run_case_expect_ok "3. notarized-api-key (path)" "notarized-api-key" "--require-notarization" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_API_KEY_ID="KEY12345" APPLE_API_ISSUER_ID="00000000-0000-0000-0000-000000000000" \
    APPLE_API_KEY_PATH="$tmp_p8"
  run_case_expect_ok "4. notarized-api-key (base64)" "notarized-api-key" "--require-notarization" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_API_KEY_ID="KEY12345" APPLE_API_ISSUER_ID="00000000-0000-0000-0000-000000000000" \
    APPLE_API_KEY_P8_BASE64="$dummy_b64"
  run_case_expect_ok "5. notarized-profile" "notarized-profile" "--require-notarization" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    NOTARY_PROFILE="auracursor-notary"
  run_case_expect_ok "6. notarized-apple-id" "notarized-apple-id" "--require-notarization" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_ID="dev@example.com" APPLE_APP_SPECIFIC_PASSWORD="$dummy_pw"
  run_case_expect_ok "7. priority api-key > profile > apple-id" "notarized-api-key" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_API_KEY_ID="KEY12345" APPLE_API_ISSUER_ID="00000000-0000-0000-0000-000000000000" \
    APPLE_API_KEY_P8_BASE64="$dummy_b64" NOTARY_PROFILE="auracursor-notary" \
    APPLE_ID="dev@example.com" APPLE_APP_SPECIFIC_PASSWORD="$dummy_pw"
  run_case_expect_ok "8. priority profile > apple-id" "notarized-profile" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    NOTARY_PROFILE="auracursor-notary" \
    APPLE_ID="dev@example.com" APPLE_APP_SPECIFIC_PASSWORD="$dummy_pw"

  # Negative / partial credential & guard tests
  run_case_expect_fail "9. unsigned + require-notarization" "--unsigned --require-notarization"
  run_case_expect_fail "10. missing signing env without --unsigned" ""
  run_case_expect_fail "11. partial signing env (missing team id)" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)"
  run_case_expect_fail "12. developer-id-unnotarized + require-notarization" "--require-notarization" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456"
  run_case_expect_fail "13. partial api-key (missing issuer & key)" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_API_KEY_ID="KEY12345"
  run_case_expect_fail "14. partial api-key (missing p8 path/base64)" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_API_KEY_ID="KEY12345" APPLE_API_ISSUER_ID="00000000-0000-0000-0000-000000000000"
  run_case_expect_fail "15. invalid base64 in APPLE_API_KEY_P8_BASE64" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_API_KEY_ID="KEY12345" APPLE_API_ISSUER_ID="00000000-0000-0000-0000-000000000000" \
    APPLE_API_KEY_P8_BASE64="!!!NOT-VALID-BASE64!!!"
  run_case_expect_fail "16. missing file at APPLE_API_KEY_PATH" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_API_KEY_ID="KEY12345" APPLE_API_ISSUER_ID="00000000-0000-0000-0000-000000000000" \
    APPLE_API_KEY_PATH="/nonexistent/path/AuthKey.p8"
  run_case_expect_fail "17. partial apple-id (missing password)" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_ID="dev@example.com"
  run_case_expect_fail "18. partial apple-id (missing APPLE_ID)" "" \
    DEVELOPER_ID_APP="Developer ID Application: Test (TEAM123456)" APPLE_TEAM_ID="TEAM123456" \
    APPLE_APP_SPECIFIC_PASSWORD="$dummy_pw"

  echo "[PASS] release.sh --check-config --self-test (${passed}/18 cases passed)"
}

if [[ "$CHECK_CONFIG" -eq 1 ]]; then
  if [[ "$SELF_TEST" -eq 1 ]]; then
    run_self_test
    exit 0
  fi
  resolve_config
  echo "mode=${SIGNING_MODE}"
  exit 0
fi

resolve_config

mkdir -p "$DIST_DIR"
ARCHIVE_PATH="$DIST_DIR/AuraCursor.xcarchive"
APP_OUT="$DIST_DIR/AuraCursor.app"
METADATA_PATH="$DIST_DIR/release-metadata.json"
DERIVED_DATA="${DERIVED_DATA_PATH:-$DIST_DIR/DerivedData}"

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
  echo "==> 3/5 Archiving Release (unsigned / ad-hoc Hardened Runtime mode)..."
  xcodebuild -project "$APP_DIR/AuraCursor.xcodeproj" \
    -scheme AuraCursor \
    -configuration Release \
    -derivedDataPath "$DERIVED_DATA" \
    -archivePath "$ARCHIVE_PATH" \
    CODE_SIGN_IDENTITY="-" \
    DEVELOPMENT_TEAM="" \
    ENABLE_HARDENED_RUNTIME=YES \
    archive -quiet
else
  echo "==> 3/5 Archiving Release with Developer ID signing + Hardened Runtime (${SIGNING_MODE})..."
  xcodebuild -project "$APP_DIR/AuraCursor.xcodeproj" \
    -scheme AuraCursor \
    -configuration Release \
    -derivedDataPath "$DERIVED_DATA" \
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
TAG="v${VERSION}-b${BUILD}"
ZIP_NAME="AuraCursor-${VERSION}-b${BUILD}-macos.zip"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"

echo "==> 4/5 Verifying code signature & packaging $ZIP_NAME..."
codesign --verify --deep --strict "$APP_OUT"
rm -f "$ZIP_PATH" "$ZIP_PATH.sha256" "$METADATA_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_OUT" "$ZIP_PATH"

NOTARIZED_BOOL="false"
if [[ "$NOTARY_MODE" != "none" ]]; then
  echo "==> 5/5 Submitting to Apple notarization & stapling (${SIGNING_MODE})..."
  NOTARY_TMP_DIR="$(make_temp_dir)"
  NOTARY_AUTH_ARGS=()
  case "$NOTARY_MODE" in
    api-key)
      API_KEY_FILE=""
      if [[ -n "${APPLE_API_KEY_PATH:-}" ]]; then
        API_KEY_FILE="$APPLE_API_KEY_PATH"
      else
        API_KEY_FILE="${NOTARY_TMP_DIR}/notary-key.p8"
        decode_base64_p8_to_temp "$API_KEY_FILE"
      fi
      NOTARY_AUTH_ARGS=(--key "$API_KEY_FILE" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER_ID")
      ;;
    profile)
      NOTARY_AUTH_ARGS=(--keychain-profile "$NOTARY_PROFILE")
      ;;
    apple-id)
      NOTARY_AUTH_ARGS=(--apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD")
      ;;
  esac

  NOTARY_JSON="${NOTARY_TMP_DIR}/notary-out.json"
  NOTARY_ERR="${NOTARY_TMP_DIR}/notary-err.log"

  set +e
  xcrun notarytool submit "$ZIP_PATH" "${NOTARY_AUTH_ARGS[@]}" --output-format json --wait >"$NOTARY_JSON" 2>"$NOTARY_ERR"
  NOTARY_EXIT=$?
  set -e

  PARSED_INFO="$(/usr/bin/python3 - "$NOTARY_JSON" <<'PY'
import json, sys
path = sys.argv[1]
sub_id = ""
status = ""
try:
    with open(path, "r", encoding="utf-8") as fh:
        data = json.load(fh)
    if isinstance(data, dict):
        sub_id = str(data.get("id") or "")
        status = str(data.get("status") or "")
except Exception:
    pass
print(f"{sub_id}\t{status}")
PY
)"
  SUBMISSION_ID="$(printf '%s' "$PARSED_INFO" | awk -F'\t' '{print $1}')"
  NOTARY_STATUS="$(printf '%s' "$PARSED_INFO" | awk -F'\t' '{print $2}')"

  if [[ "$NOTARY_EXIT" -ne 0 || "$NOTARY_STATUS" != "Accepted" ]]; then
    echo "Error: Apple notarization failed (exit=${NOTARY_EXIT}, status=${NOTARY_STATUS:-unknown}, id=${SUBMISSION_ID:-none})." >&2
    if [[ -s "$NOTARY_JSON" ]]; then
      cat "$NOTARY_JSON" >&2
      echo "" >&2
    fi
    if [[ -s "$NOTARY_ERR" ]]; then
      cat "$NOTARY_ERR" >&2
    fi
    if [[ "$SUBMISSION_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]; then
      echo "Fetching Apple notarization log for submission ${SUBMISSION_ID}..." >&2
      xcrun notarytool log "$SUBMISSION_ID" "${NOTARY_AUTH_ARGS[@]}" >&2 || true
    fi
    exit 1
  fi

  xcrun stapler staple "$APP_OUT"
  xcrun stapler validate "$APP_OUT"
  rm -f "$ZIP_PATH"
  ditto -c -k --sequesterRsrc --keepParent "$APP_OUT" "$ZIP_PATH"
  spctl --assess --type execute --verbose=4 "$APP_OUT"
  NOTARIZED_BOOL="true"
else
  echo "==> 5/5 Skipping notarization (mode=${SIGNING_MODE})."
fi

(cd "$DIST_DIR" && shasum -a 256 "$ZIP_NAME" > "$ZIP_NAME.sha256")
SHA256="$(awk '{print $1}' "$ZIP_PATH.sha256")"

/usr/bin/python3 - "$METADATA_PATH" "$VERSION" "$BUILD" "$TAG" "$ZIP_NAME" "$ZIP_PATH" "$SHA256" "$SIGNING_MODE" "$NOTARIZED_BOOL" <<'PY'
import json, sys
dest, version, build, tag, zip_name, zip_path, sha256, signing_mode, notarized_str = sys.argv[1:10]
payload = {
    "version": version,
    "build": build,
    "tag": tag,
    "zip_name": zip_name,
    "zip_path": zip_path,
    "sha256": sha256,
    "signing_mode": signing_mode,
    "notarized": notarized_str == "true",
}
with open(dest, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, indent=2, ensure_ascii=False)
    fh.write("\n")
PY

echo "Release artifact ready (${SIGNING_MODE}, notarized=${NOTARIZED_BOOL}):"
echo "  $ZIP_PATH"
echo "  $ZIP_PATH.sha256"
echo "  $METADATA_PATH"
echo ""
echo "Homebrew Cask snippet (packaging/homebrew/auracursor.rb):"
echo "  version \"${VERSION},${BUILD}\""
echo "  sha256 \"${SHA256}\""
echo "  # Release tag convention: ${TAG}"
