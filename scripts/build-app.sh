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

SIGN_IDENTITY="${SIGN_IDENTITY:--}"
DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}"
UNIVERSAL="${UNIVERSAL:-0}"
MARKETING_VERSION="${MARKETING_VERSION:-}"
CURRENT_PROJECT_VERSION="${CURRENT_PROJECT_VERSION:-}"
SPARKLE_PUBLIC_ED_KEY="${SPARKLE_PUBLIC_ED_KEY:-}"
SPARKLE_FEED_URL="${SPARKLE_FEED_URL:-}"

XCODEBUILD_ARGS=(
  -project Vellum.xcodeproj
  -scheme Vellum
  -configuration Release
  -derivedDataPath build/DerivedData
)

if [[ "$UNIVERSAL" == "1" ]]; then
  echo "Building universal binary (arm64 + x86_64)..."
  XCODEBUILD_ARGS+=(ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO)
fi

if [[ -n "$MARKETING_VERSION" ]]; then
  XCODEBUILD_ARGS+=("MARKETING_VERSION=$MARKETING_VERSION")
fi

if [[ -n "$CURRENT_PROJECT_VERSION" ]]; then
  XCODEBUILD_ARGS+=("CURRENT_PROJECT_VERSION=$CURRENT_PROJECT_VERSION")
fi

if [[ -n "$SPARKLE_PUBLIC_ED_KEY" ]]; then
  XCODEBUILD_ARGS+=("SPARKLE_PUBLIC_ED_KEY=$SPARKLE_PUBLIC_ED_KEY")
fi

if [[ -n "$SPARKLE_FEED_URL" ]]; then
  XCODEBUILD_ARGS+=("SPARKLE_FEED_URL=$SPARKLE_FEED_URL")
fi

DEVELOPER_ID_SIGN=0
if [[ -n "$SIGN_IDENTITY" && "$SIGN_IDENTITY" != "-" ]]; then
  DEVELOPER_ID_SIGN=1
  XCODEBUILD_ARGS+=(
    CODE_SIGN_STYLE=Manual
    "CODE_SIGN_IDENTITY=$SIGN_IDENTITY"
    "DEVELOPMENT_TEAM=$DEVELOPMENT_TEAM"
    ENABLE_HARDENED_RUNTIME=YES
    "OTHER_CODE_SIGN_FLAGS=--timestamp"
  )
fi

echo "Building Vellum (Release)..."
xcodebuild "${XCODEBUILD_ARGS[@]}" build

rm -rf build/Vellum.app
cp -R build/DerivedData/Build/Products/Release/Vellum.app build/Vellum.app

if [[ "$DEVELOPER_ID_SIGN" == "1" ]]; then
  echo "Signing Vellum.app inside-out with identity: $SIGN_IDENTITY"
  APP_BUNDLE="build/Vellum.app"
  SPARKLE_FW="$APP_BUNDLE/Contents/Frameworks/Sparkle.framework"

  if [[ -d "$SPARKLE_FW" ]]; then
    while IFS= read -r -d '' xpc; do
      codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$xpc"
    done < <(find "$SPARKLE_FW" -type d -name "*.xpc" -print0)

    while IFS= read -r -d '' nested_app; do
      codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$nested_app"
    done < <(find "$SPARKLE_FW" -type d -name "*.app" -print0)

    while IFS= read -r -d '' autoupdate; do
      codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$autoupdate"
    done < <(find "$SPARKLE_FW" -type f -name "Autoupdate" -print0)

    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$SPARKLE_FW"
  fi

  APPEX="$APP_BUNDLE/Contents/PlugIns/VellumQuickLook.appex"
  if [[ -d "$APPEX" ]]; then
    codesign --force --options runtime --timestamp \
      --entitlements "Resources/QuickLook/VellumQuickLook.entitlements" \
      --sign "$SIGN_IDENTITY" "$APPEX"
  fi

  CLI_BIN="$APP_BUNDLE/Contents/MacOS/vellum-cli"
  if [[ -f "$CLI_BIN" ]]; then
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$CLI_BIN"
  fi

  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
fi

echo "Verifying code signature..."
codesign --verify --deep --strict build/Vellum.app

echo "Built: $APP_DIR/build/Vellum.app"
