#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DEST_APP="/Applications/Vellum.app"

bash "$SCRIPT_DIR/build-app.sh"

pkill -x Vellum || true
sleep 0.3

rm -rf "$DEST_APP"
cp -R "$APP_DIR/build/Vellum.app" "$DEST_APP"

echo "Verifying installed signature..."
codesign --verify --deep --strict "$DEST_APP"

echo "Registering with LaunchServices..."
/System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister -f -R -trusted "$DEST_APP"

echo "Installed: $DEST_APP"
