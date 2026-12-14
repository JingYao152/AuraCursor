#!/usr/bin/env bash
set -euo pipefail

MODE=""
PROFILE_NAME=""
KEY_PATH=""
KEY_ID=""
ISSUER_ID=""
APPLE_ID_ARG=""
TEAM_ID_ARG=""

usage() {
  cat <<'USAGE'
Usage:
  ./scripts/setup-notary-profile.sh --check [--profile <name>]
  ./scripts/setup-notary-profile.sh --store --profile <name> [--key <AuthKey.p8> --key-id <id> --issuer <uuid>]
  ./scripts/setup-notary-profile.sh --store --profile <name> [--apple-id <email> --team-id <team_id>]
  ./scripts/setup-notary-profile.sh --help

Helper for inspecting local Developer ID signing identities and storing Apple
notarytool credentials safely inside the macOS login Keychain.

Options:
  --check              Read-only check of Developer ID Application identities in Keychain
  --store              Store credentials into Keychain via `xcrun notarytool store-credentials`
  --profile <name>     Keychain profile name (e.g. "auracursor-notary")
  --key <path>         Path to App Store Connect API Key (.p8) for --store
  --key-id <id>        App Store Connect API Key ID for --store
  --issuer <uuid>      App Store Connect Issuer ID (UUID) for --store
  --apple-id <email>   Apple ID email (fallback mode; password prompted interactively by notarytool)
  --team-id <id>       10-character Apple Team ID (fallback mode)
  -h, --help           Show this help message

Security notes:
  - Never echoes secrets or writes credentials into repository files.
  - Prefer App Store Connect API Key (.p8) or Keychain Profile over plaintext password env vars.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check)
      if [[ -n "$MODE" && "$MODE" != "check" ]]; then
        echo "Error: --check and --store are mutually exclusive." >&2
        exit 1
      fi
      MODE="check"
      shift
      ;;
    --store)
      if [[ -n "$MODE" && "$MODE" != "store" ]]; then
        echo "Error: --check and --store are mutually exclusive." >&2
        exit 1
      fi
      MODE="store"
      shift
      ;;
    --profile)
      [[ $# -ge 2 ]] || { echo "Error: --profile requires a value." >&2; exit 1; }
      PROFILE_NAME="$2"
      shift 2
      ;;
    --key)
      [[ $# -ge 2 ]] || { echo "Error: --key requires a value." >&2; exit 1; }
      KEY_PATH="$2"
      shift 2
      ;;
    --key-id)
      [[ $# -ge 2 ]] || { echo "Error: --key-id requires a value." >&2; exit 1; }
      KEY_ID="$2"
      shift 2
      ;;
    --issuer)
      [[ $# -ge 2 ]] || { echo "Error: --issuer requires a value." >&2; exit 1; }
      ISSUER_ID="$2"
      shift 2
      ;;
    --apple-id)
      [[ $# -ge 2 ]] || { echo "Error: --apple-id requires a value." >&2; exit 1; }
      APPLE_ID_ARG="$2"
      shift 2
      ;;
    --team-id)
      [[ $# -ge 2 ]] || { echo "Error: --team-id requires a value." >&2; exit 1; }
      TEAM_ID_ARG="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "$MODE" ]]; then
  usage
  exit 1
fi

if [[ "$MODE" == "check" ]]; then
  echo "=== AuraCursor Local Developer ID & Notarization Check (read-only) ==="
  IDENTITIES="$(security find-identity -v -p codesigning 2>&1 || true)"
  DEV_ID_LINES="$(grep -F "Developer ID Application:" <<< "$IDENTITIES" || true)"

  if [[ -n "$DEV_ID_LINES" ]]; then
    echo "[OK] Found Developer ID Application signing identity:"
    printf '%s\n' "$DEV_ID_LINES"
  else
    echo "[INFO] No valid 'Developer ID Application' certificate found in local Keychain."
    echo ""
    echo "Next steps when you obtain an Apple Developer ID certificate:"
    echo "  1. Download & double-click your Developer ID Application certificate (.cer / .p12) into login Keychain."
    echo "  2. Create an App Store Connect API Key (.p8) and store a Keychain profile:"
    echo "     ./scripts/setup-notary-profile.sh --store --profile auracursor-notary --key ~/AuthKey_XXXX.p8 --key-id XXXX --issuer <UUID>"
    echo "  3. Run a signed & notarized release locally:"
    echo "     DEVELOPER_ID_APP=\"Developer ID Application: Your Name (TEAMID)\" \\"
    echo "     APPLE_TEAM_ID=\"TEAMID\" \\"
    echo "     NOTARY_PROFILE=\"auracursor-notary\" \\"
    echo "     ./scripts/release.sh --require-notarization"
    echo ""
    echo "Until then, local & CI builds work seamlessly in --unsigned Hardened Runtime mode:"
    echo "  ./scripts/release.sh --unsigned"
  fi

  if [[ -n "$PROFILE_NAME" ]]; then
    echo ""
    echo "Profile guidance for '${PROFILE_NAME}':"
    echo "  To verify connectivity with Apple Notary Service (requires network & stored profile):"
    echo "    xcrun notarytool history --keychain-profile \"${PROFILE_NAME}\""
    echo "  To create or overwrite this profile in login Keychain:"
    echo "    ./scripts/setup-notary-profile.sh --store --profile \"${PROFILE_NAME}\""
  fi
  exit 0
fi

if [[ "$MODE" == "store" ]]; then
  if [[ -z "$PROFILE_NAME" ]]; then
    echo "Error: --store requires --profile <name>." >&2
    exit 1
  fi

  if [[ ( -n "$KEY_PATH" || -n "$KEY_ID" || -n "$ISSUER_ID" ) && ( -n "$APPLE_ID_ARG" || -n "$TEAM_ID_ARG" ) ]]; then
    echo "Error: API Key options (--key/--key-id/--issuer) and Apple ID options (--apple-id/--team-id) are mutually exclusive." >&2
    exit 1
  fi

  if [[ -n "$KEY_PATH" || -n "$KEY_ID" || -n "$ISSUER_ID" ]]; then
    if [[ -z "$KEY_PATH" || -z "$KEY_ID" || -z "$ISSUER_ID" ]]; then
      echo "Error: API Key mode requires all three of --key, --key-id, and --issuer." >&2
      exit 1
    fi
    if [[ ! -f "$KEY_PATH" || ! -r "$KEY_PATH" ]]; then
      echo "Error: API Key file is missing or unreadable: $KEY_PATH" >&2
      exit 1
    fi
    echo "Storing App Store Connect API Key credentials into Keychain profile '${PROFILE_NAME}'..."
    exec xcrun notarytool store-credentials "$PROFILE_NAME" \
      --key "$KEY_PATH" \
      --key-id "$KEY_ID" \
      --issuer "$ISSUER_ID"
  elif [[ -n "$APPLE_ID_ARG" || -n "$TEAM_ID_ARG" ]]; then
    if [[ -z "$APPLE_ID_ARG" || -z "$TEAM_ID_ARG" ]]; then
      echo "Error: Apple ID mode requires both --apple-id and --team-id." >&2
      exit 1
    fi
    echo "Storing Apple ID credentials into Keychain profile '${PROFILE_NAME}' (password will be prompted interactively)..."
    exec xcrun notarytool store-credentials "$PROFILE_NAME" \
      --apple-id "$APPLE_ID_ARG" \
      --team-id "$TEAM_ID_ARG"
  else
    echo "Launching interactive notarytool credential setup for Keychain profile '${PROFILE_NAME}'..."
    exec xcrun notarytool store-credentials "$PROFILE_NAME"
  fi
fi
