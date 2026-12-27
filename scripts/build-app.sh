#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

if [[ ! -f "Resources/Web/vendor/mermaid.min.js" || ! -f "Resources/Vendor/plantuml.jar" ]]; then
  echo "Vendor assets missing — running setup-vendor.sh..."
  bash "$SCRIPT_DIR/setup-vendor.sh"
fi

if [[ ! -f "Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png" ]]; then
  echo "Generating app icon and brand assets..."
  swift "$SCRIPT_DIR/generate-brand-assets.swift"
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "Error: xcodegen not installed. Run: brew install xcodegen" >&2
  exit 1
fi

echo "Generating Vellum.xcodeproj..."
xcodegen generate

echo "Building Vellum (Release)..."
xcodebuild \
  -project Vellum.xcodeproj \
  -scheme Vellum \
  -configuration Release \
  -derivedDataPath build/DerivedData \
  build

rm -rf build/Vellum.app
cp -R build/DerivedData/Build/Products/Release/Vellum.app build/Vellum.app

echo "Verifying code signature..."
codesign --verify --deep --strict build/Vellum.app

echo "Built: $APP_DIR/build/Vellum.app"
