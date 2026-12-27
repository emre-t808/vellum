#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

DMG_PATH=""
TAG=""
REPO="emre-t808/vellum"
KEY_FILE=""
OUTPUT="build/dist/appcast.xml"
NOTES_FILE=""

usage() {
  cat <<'EOF'
Usage: scripts/generate-appcast.sh --dmg PATH --tag vX.Y.Z --key-file PATH [options]

Options:
  --dmg PATH          Path to the packaged .dmg file (required)
  --tag TAG           Release tag, e.g. v2.0.0 (required)
  --repo OWNER/REPO   GitHub repository (default: emre-t808/vellum)
  --key-file PATH     Path to Sparkle EdDSA private key file (required)
  --output PATH       Output appcast XML path (default: build/dist/appcast.xml)
  --notes-file PATH   Optional Markdown release notes file matching the release
  -h, --help          Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dmg)
      DMG_PATH="$2"
      shift 2
      ;;
    --tag)
      TAG="$2"
      shift 2
      ;;
    --repo)
      REPO="$2"
      shift 2
      ;;
    --key-file)
      KEY_FILE="$2"
      shift 2
      ;;
    --output)
      OUTPUT="$2"
      shift 2
      ;;
    --notes-file)
      NOTES_FILE="$2"
      shift 2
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

if [[ -z "$DMG_PATH" || -z "$TAG" || -z "$KEY_FILE" ]]; then
  echo "Error: --dmg, --tag, and --key-file are required." >&2
  usage >&2
  exit 1
fi

if [[ ! -f "$DMG_PATH" ]]; then
  echo "Error: DMG not found at $DMG_PATH" >&2
  exit 1
fi

if [[ ! -f "$KEY_FILE" ]]; then
  echo "Error: Sparkle EdDSA key file not found at $KEY_FILE" >&2
  exit 1
fi

GENERATE_APPCAST=""
if [[ -n "${SPARKLE_BIN_DIR:-}" && -x "${SPARKLE_BIN_DIR}/generate_appcast" ]]; then
  GENERATE_APPCAST="${SPARKLE_BIN_DIR}/generate_appcast"
elif command -v generate_appcast >/dev/null 2>&1; then
  GENERATE_APPCAST="$(command -v generate_appcast)"
elif [[ -d "build/DerivedData/SourcePackages" ]]; then
  GENERATE_APPCAST="$(find build/DerivedData/SourcePackages -name generate_appcast -type f -perm +111 2>/dev/null | head -n 1 || true)"
fi

if [[ -z "$GENERATE_APPCAST" || ! -x "$GENERATE_APPCAST" ]]; then
  echo "Error: generate_appcast binary not found." >&2
  echo "Set SPARKLE_BIN_DIR or build the project once to resolve Sparkle's SwiftPM artifact." >&2
  exit 1
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/vellum-appcast.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT

DMG_BASENAME="$(basename "$DMG_PATH")"
DMG_STEM="${DMG_BASENAME%.dmg}"
cp "$DMG_PATH" "$WORK_DIR/$DMG_BASENAME"

if [[ -n "$NOTES_FILE" && -f "$NOTES_FILE" ]]; then
  cp "$NOTES_FILE" "$WORK_DIR/${DMG_STEM}.md"
fi

mkdir -p "$(dirname "$OUTPUT")"

echo "Generating appcast with: $GENERATE_APPCAST"
"$GENERATE_APPCAST" \
  --ed-key-file "$KEY_FILE" \
  --download-url-prefix "https://github.com/${REPO}/releases/download/${TAG}/" \
  --link "https://github.com/${REPO}" \
  --full-release-notes-url "https://github.com/${REPO}/releases/tag/${TAG}" \
  -o "$OUTPUT" \
  "$WORK_DIR"

echo "Validating appcast XML..."
xmllint --noout "$OUTPUT"

if ! grep -q "sparkle:edSignature=" "$OUTPUT"; then
  echo "Error: generated appcast does not contain sparkle:edSignature=" >&2
  exit 1
fi

echo "Generated appcast: $OUTPUT"
