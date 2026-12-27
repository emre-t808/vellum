# Vellum Brand & Asset Kit

Official **Mid-Century Design V** brand assets for Vellum. All generated files are produced deterministically by:

```bash
swift scripts/generate-brand-assets.swift
```

## Palette

| Role | Hex |
| :--- | :--- |
| Parchment Background | `#F5EDE1` |
| Terracotta Vermilion | `#DF6337` |
| Forest Charcoal | `#2A332D` |
| Ochre Gold Intersection | `#E1A940` |

## Asset Inventory

### Source Artwork (`Brand/source/`)
- `vellum-icon-master-1024.png` — 1024×1024 opaque RGB PNG master
- `vellum-icon-master-1024.jpg` — 1024×1024 JPEG master (quality 95)
- `vellum-mark.svg` — Scalable vector mark with parchment background
- `vellum-mark-transparent.svg` — Scalable vector mark (transparent background, overlays/slides)

### App Store & macOS Icons (`Brand/app-icons/` + `Resources/Assets.xcassets/AppIcon.appiconset/`)
- `appstore-1024-opaque.png` — 1024×1024 opaque 24-bit RGB PNG (no alpha; App Store Connect compliant)
- `macos-squircle-1024.png` / `macos-squircle-512.png` — Transparent-background macOS squircle with subtle shadow
- `Vellum.icns` — Multi-resolution macOS icon bundle
- `Resources/Assets.xcassets/AppIcon.appiconset/` — Complete Xcode macOS iconset (`16x16` through `512x512@2x`)

### Web & Favicons (`Brand/web/`)
- `favicon.ico` — Multi-resolution ICO (`16×16`, `32×32`, `48×48`)
- `favicon-16x16.png`, `favicon-32x32.png`, `favicon-48x48.png`
- `apple-touch-icon-180x180.png` — iOS/Safari home screen icon
- `android-chrome-192x192.png`, `android-chrome-512x512.png` — PWA manifest icons

### Social Media & Marketing (`Brand/social/`)
- `avatar-1024x1024.png` — High-res profile avatar (X, LinkedIn, GitHub, Instagram, Discord, Mastodon)
- `avatar-400x400.png` — Standard web/X avatar
- `producthunt-thumbnail-240x240.png` — Product Hunt launch thumbnail
- `og-card-1200x630.png` — Open Graph / Slack / LinkedIn / iMessage link preview card
- `github-social-preview-1280x640.png` — GitHub repository Social Preview banner
- `x-header-1500x500.png` — X/Twitter profile header (left avatar clearance included)
