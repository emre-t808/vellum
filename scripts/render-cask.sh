#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

VERSION=""
SHA256=""
SHA256_FILE=""
TEMPLATE="packaging/homebrew/vellum.rb.template"
OUTPUT="build/dist/vellum.rb"

usage() {
  cat <<'EOF'
Usage: scripts/render-cask.sh --version X.Y.Z (--sha256 HASH | --sha256-file PATH) [options]

Options:
  --version VER         Version string without leading 'v', e.g. 2.0.0 (required)
  --sha256 HASH         64-character lowercase hex SHA-256 digest
  --sha256-file PATH    File containing SHA-256 digest (e.g. Vellum-2.0.0.dmg.sha256)
  --template PATH       Template path (default: packaging/homebrew/vellum.rb.template)
  --output PATH         Output cask path (default: build/dist/vellum.rb)
  -h, --help            Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      VERSION="$2"
      shift 2
      ;;
    --sha256)
      SHA256="$2"
      shift 2
      ;;
    --sha256-file)
      SHA256_FILE="$2"
      shift 2
      ;;
    --template)
      TEMPLATE="$2"
      shift 2
      ;;
    --output)
      OUTPUT="$2"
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

VERSION="${VERSION#v}"
if [[ -z "$VERSION" ]]; then
  echo "Error: --version is required." >&2
  usage >&2
  exit 1
fi

if [[ -n "$SHA256_FILE" ]]; then
  if [[ ! -f "$SHA256_FILE" ]]; then
    echo "Error: SHA-256 file not found at $SHA256_FILE" >&2
    exit 1
  fi
  SHA256="$(awk '{print $1}' "$SHA256_FILE" | head -n 1)"
fi

if [[ -z "$SHA256" ]]; then
  echo "Error: --sha256 or --sha256-file is required." >&2
  usage >&2
  exit 1
fi

if [[ ! "$SHA256" =~ ^[0-9a-fA-F]{64}$ ]]; then
  echo "Error: invalid SHA-256 digest: $SHA256" >&2
  exit 1
fi
SHA256="$(printf '%s' "$SHA256" | tr '[:upper:]' '[:lower:]')"

if [[ ! -f "$TEMPLATE" ]]; then
  echo "Error: template not found at $TEMPLATE" >&2
  exit 1
fi

mkdir -p "$(dirname "$OUTPUT")"

sed -e "s/{{VERSION}}/${VERSION}/g" -e "s/{{SHA256}}/${SHA256}/g" "$TEMPLATE" > "$OUTPUT"

echo "Validating generated Homebrew Cask syntax..."
ruby -c "$OUTPUT"

echo "Rendered: $OUTPUT"
