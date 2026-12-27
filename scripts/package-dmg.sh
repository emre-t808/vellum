#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

APP_PATH="build/Vellum.app"
OUTPUT_DMG=""
VERSION=""
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
SKIP_BUILD=0
REQUIRE_CREATE_DMG=0

usage() {
  cat <<'EOF'
Usage: scripts/package-dmg.sh [options]

Options:
  --app PATH             Path to Vellum.app (default: build/Vellum.app)
  --output PATH          Output .dmg path (default: build/dist/Vellum-<version>.dmg)
  --version VER          Override version string (default: read from Info.plist)
  --sign-identity ID     Optional codesign identity to sign the resulting .dmg
  --skip-build           Do not run build-app.sh if --app is missing
  --require-create-dmg   Fail if create-dmg is not installed instead of falling back to hdiutil
  -h, --help             Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app)
      APP_PATH="$2"
      shift 2
      ;;
    --output)
      OUTPUT_DMG="$2"
      shift 2
      ;;
    --version)
      VERSION="$2"
      shift 2
      ;;
    --sign-identity)
      SIGN_IDENTITY="$2"
      shift 2
      ;;
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    --require-create-dmg)
      REQUIRE_CREATE_DMG=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ ! -d "$APP_PATH" ]]; then
  if [[ "$SKIP_BUILD" == "1" ]]; then
    echo "Error: app bundle not found at $APP_PATH" >&2
    exit 1
  fi
  echo "App bundle missing at $APP_PATH — running scripts/build-app.sh..."
  bash "$SCRIPT_DIR/build-app.sh"
fi

if [[ -z "$VERSION" ]]; then
  VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist")"
fi

if [[ -z "$VERSION" ]]; then
  echo "Error: could not determine version from $APP_PATH/Contents/Info.plist" >&2
  exit 1
fi

if [[ -z "$OUTPUT_DMG" ]]; then
  OUTPUT_DMG="build/dist/Vellum-${VERSION}.dmg"
fi

mkdir -p "$(dirname "$OUTPUT_DMG")"
rm -f "$OUTPUT_DMG" "${OUTPUT_DMG}.sha256"

# Detach any pre-existing Vellum volume mounts cleanly.
for vol in /Volumes/Vellum*; do
  if [[ -d "$vol" ]]; then
    echo "Detaching existing volume mount: $vol"
    hdiutil detach "$vol" -force >/dev/null 2>&1 || true
  fi
done

VOLICON=""
if [[ -f "Brand/app-icons/Vellum.icns" ]]; then
  VOLICON="Brand/app-icons/Vellum.icns"
elif [[ -f "$APP_PATH/Contents/Resources/AppIcon.icns" ]]; then
  VOLICON="$APP_PATH/Contents/Resources/AppIcon.icns"
fi

STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/vellum-dmg.XXXXXX")"
trap 'rm -rf "$STAGE_DIR"' EXIT

cp -R "$APP_PATH" "$STAGE_DIR/Vellum.app"

if command -v create-dmg >/dev/null 2>&1; then
  echo "Packaging $OUTPUT_DMG with create-dmg..."
  CREATE_DMG_ARGS=(
    --volname "Vellum"
    --window-pos 200 120
    --window-size 600 380
    --icon-size 112
    --icon "Vellum.app" 160 185
    --hide-extension "Vellum.app"
    --app-drop-link 440 185
    --no-internet-enable
  )
  if [[ -n "$VOLICON" ]]; then
    CREATE_DMG_ARGS+=(--volicon "$VOLICON")
  fi
  create-dmg "${CREATE_DMG_ARGS[@]}" "$OUTPUT_DMG" "$STAGE_DIR"
else
  if [[ "$REQUIRE_CREATE_DMG" == "1" ]]; then
    echo "Error: create-dmg is not installed. Run: brew install create-dmg" >&2
    exit 1
  fi
  echo "create-dmg not found — falling back to hdiutil..."
  ln -s /Applications "$STAGE_DIR/Applications"
  if [[ -n "$VOLICON" ]]; then
    cp "$VOLICON" "$STAGE_DIR/.VolumeIcon.icns"
  fi
  hdiutil create -volname "Vellum" -srcfolder "$STAGE_DIR" -ov -format UDZO "$OUTPUT_DMG"
fi

if [[ -n "$SIGN_IDENTITY" && "$SIGN_IDENTITY" != "-" ]]; then
  echo "Signing DMG with identity: $SIGN_IDENTITY"
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$OUTPUT_DMG"
fi

echo "Verifying DMG..."
hdiutil verify "$OUTPUT_DMG"

SHA256="$(shasum -a 256 "$OUTPUT_DMG" | awk '{print $1}')"
BASENAME="$(basename "$OUTPUT_DMG")"
printf "%s  %s\n" "$SHA256" "$BASENAME" > "${OUTPUT_DMG}.sha256"

echo "Created: $OUTPUT_DMG"
echo "SHA-256: $SHA256"
echo "Checksum file: ${OUTPUT_DMG}.sha256"
