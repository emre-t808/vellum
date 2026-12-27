# Releasing Vellum

Vellum uses **Sparkle 2** for in-app automatic updates, a **`.dmg` packaging script**, a **GitHub Actions release workflow**, and a **Homebrew Cask** template.

## One-Time Setup

### 1. Generate Sparkle 2 EdDSA Signing Keys

Build Vellum once so SwiftPM resolves Sparkle, then run Sparkle's `generate_keys` tool:

```bash
bash scripts/build-app.sh
GENERATE_KEYS="$(find build/DerivedData/SourcePackages -name generate_keys -type f -perm +111 | head -n 1)"
"$GENERATE_KEYS"
```

This stores your Ed25519 **private key** in your macOS login Keychain and prints your **public key**.

To export the private key for GitHub Actions:

```bash
"$GENERATE_KEYS" -x /tmp/sparkle_ed_private_key
cat /tmp/sparkle_ed_private_key
rm -f /tmp/sparkle_ed_private_key
```

> Keep the private key secret. Anyone with it can sign updates for existing Vellum installs.

### 2. Configure GitHub Repository Variables & Secrets

Go to **Settings → Secrets and variables → Actions** in `emre-t808/vellum`:

| Name | Type | Required | Purpose |
| :--- | :--- | :--- | :--- |
| `SPARKLE_PUBLIC_ED_KEY` | Variable (or Secret) | Yes (for auto-updates) | Base64 Ed25519 public key embedded into `Info.plist` as `SUPublicEDKey` |
| `SPARKLE_PRIVATE_KEY` | Secret | Yes (for auto-updates) | Exported Ed25519 private key used by `generate_appcast` |
| `APPLE_CERTIFICATE_P12_BASE64` | Secret | Optional | Base64-encoded Developer ID Application `.p12` certificate |
| `APPLE_CERTIFICATE_PASSWORD` | Secret | Optional | Password for the `.p12` certificate |
| `APPLE_SIGNING_IDENTITY` | Secret | Optional | Full signing identity, e.g. `Developer ID Application: Name (TEAMID)` |
| `APPLE_DEVELOPMENT_TEAM` | Secret | Optional | Apple Developer Team ID |
| `APPLE_NOTARY_APPLE_ID` | Secret | Optional | Apple ID email for `xcrun notarytool` |
| `APPLE_NOTARY_TEAM_ID` | Secret | Optional | Apple Developer Team ID for notarization |
| `APPLE_NOTARY_APP_PASSWORD` | Secret | Optional | App-specific password for notarization |
| `HOMEBREW_TAP_TOKEN` | Secret | Optional | GitHub PAT with write access to your tap repo |
| `HOMEBREW_TAP_REPO` | Variable | Optional | Tap repository (defaults to `emre-t808/homebrew-tap`) |

If Apple Developer ID secrets are not set, the release workflow still builds and publishes an ad-hoc signed universal `.dmg` and Homebrew Cask.

If Sparkle keys are not set, local/ad-hoc builds still run cleanly; **Check for Updates…** will inform the user that automatic updates are not configured in that build.

## Cutting a Release

1. Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml` (CI also overrides these from the tag and `MAJOR*10000 + MINOR*100 + PATCH`).
2. Commit and push a version tag:

   ```bash
   git tag v2.0.1
   git push origin main --tags
   ```

3. GitHub Actions ([`.github/workflows/release.yml`](../.github/workflows/release.yml)) will:
   - Vendor web and PlantUML assets
   - Generate the Xcode project and run unit tests
   - Build a universal (`arm64` + `x86_64`) Release `Vellum.app`
   - Sign with Developer ID + Hardened Runtime (if secrets are configured)
   - Package `Vellum-<version>.dmg` with `create-dmg` and generate `.sha256`
   - Notarize and staple the `.dmg` (if notarization secrets are configured)
   - Generate and validate `appcast.xml` with Sparkle's EdDSA signature (if `SPARKLE_PRIVATE_KEY` is configured)
   - Render and syntax-check `vellum.rb` from [`packaging/homebrew/vellum.rb.template`](../packaging/homebrew/vellum.rb.template)
   - Publish all assets to the GitHub Release and optionally update `Casks/vellum.rb` in the Homebrew tap

You can also trigger the workflow manually from **Actions → Release → Run workflow** (with optional `dry_run` and `prerelease` flags).

## Local Packaging Commands

```bash
# Build Release Vellum.app
bash scripts/build-app.sh

# Package .dmg (uses create-dmg when available, otherwise falls back to hdiutil)
bash scripts/package-dmg.sh --skip-build

# Render Homebrew Cask from the generated checksum
bash scripts/render-cask.sh \
  --version 2.0.0 \
  --sha256-file build/dist/Vellum-2.0.0.dmg.sha256 \
  --output build/dist/vellum.rb

# Generate Sparkle appcast locally
bash scripts/generate-appcast.sh \
  --dmg build/dist/Vellum-2.0.0.dmg \
  --tag v2.0.0 \
  --key-file /path/to/sparkle_ed_private_key
```

## Notes on Homebrew Tap

Create a public repository `emre-t808/homebrew-tap` containing `Casks/vellum.rb`. Once published, users can install Vellum via:

```bash
brew install --cask emre-t808/tap/vellum
```

Because `auto_updates true` is set in the cask, Sparkle handles in-app updates after installation, and `brew livecheck` tracks `appcast.xml`.
