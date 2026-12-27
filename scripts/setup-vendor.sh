#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WEB_VENDOR_DIR="$APP_DIR/Resources/Web/vendor"
JAR_VENDOR_DIR="$APP_DIR/Resources/Vendor"

mkdir -p "$WEB_VENDOR_DIR" "$JAR_VENDOR_DIR"

TMP_DIR="$(mktemp -d /tmp/vellum-vendor.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Fetching marked, mermaid, and highlight.js..."
(
  cd "$TMP_DIR"
  npm init -y >/dev/null 2>&1
  npm install --no-audit --no-fund marked mermaid @highlightjs/cdn-assets >/dev/null
)

cp "$TMP_DIR/node_modules/marked/lib/marked.umd.js" "$WEB_VENDOR_DIR/marked.umd.js"
cp "$TMP_DIR/node_modules/mermaid/dist/mermaid.min.js" "$WEB_VENDOR_DIR/mermaid.min.js"
cp "$TMP_DIR/node_modules/@highlightjs/cdn-assets/highlight.min.js" "$WEB_VENDOR_DIR/highlight.min.js"
cp "$TMP_DIR/node_modules/@highlightjs/cdn-assets/styles/github.min.css" "$WEB_VENDOR_DIR/github.min.css"
cp "$TMP_DIR/node_modules/@highlightjs/cdn-assets/styles/github-dark.min.css" "$WEB_VENDOR_DIR/github-dark.min.css"

PLANTUML_JAR=""
for candidate in \
  /opt/homebrew/opt/plantuml/libexec/plantuml*.jar \
  /usr/local/opt/plantuml/libexec/plantuml*.jar; do
  if [[ -f "$candidate" ]]; then
    PLANTUML_JAR="$candidate"
    break
  fi
done

if [[ -z "$PLANTUML_JAR" ]]; then
  echo "Warning: plantuml.jar not found under Homebrew opt paths." >&2
  echo "Install with: brew install plantuml graphviz" >&2
  exit 1
fi

cp "$PLANTUML_JAR" "$JAR_VENDOR_DIR/plantuml.jar"

echo "Vendor assets ready:"
ls -lh "$WEB_VENDOR_DIR" "$JAR_VENDOR_DIR"
