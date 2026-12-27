<p align="center">
  <img src="Brand/app-icons/macos-squircle-512.png" alt="Vellum App Icon" width="112" height="112" />
</p>

<h1 align="center">Vellum</h1>

<p align="center">
  A minimalist, offline-first native macOS reader for <strong>Markdown</strong>, <strong>HTML</strong>, <strong>Mermaid</strong>, and <strong>UML (PlantUML)</strong>.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-2A332D?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0-DF6337?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/License-MIT-E1A940?style=flat-square" alt="MIT License" />
  <img src="https://img.shields.io/badge/Rendering-100%25%20Offline-2A332D?style=flat-square" alt="100% Offline" />
</p>

---

## Screenshots

### Markdown Reader (Light Mode)
YAML frontmatter pills, GFM tables, task lists, GitHub callout alerts, syntax-highlighted code blocks, relative local images, and outline navigation.

![Vellum Markdown Reader in Light Mode](docs/screenshots/showcase-light.png)

### Embedded Mermaid & PlantUML Diagrams (Dark Mode)
Fenced `mermaid`, `uml`, `puml`, and `plantuml` blocks render inline as interactive SVG cards with zoom, lightbox expand, and copy controls — live-themed across Light and Dark modes.

![Vellum Embedded Mermaid and PlantUML Diagrams in Dark Mode](docs/screenshots/diagrams-dark.png)

### Standalone Diagram Canvas
Open `.mmd`, `.mermaid`, `.puml`, `.plantuml`, `.uml`, `.iuml`, or `.wsd` files directly on a full-viewport pan/zoom dot-grid canvas with auto-fit and SVG copy.

![Vellum Standalone PlantUML Canvas](docs/screenshots/standalone-uml.png)

---

## Supported Formats

| Format | Extensions | Engine & Highlights |
| :--- | :--- | :--- |
| **Markdown** | `.md`, `.markdown`, `.mdown`, `.mkd`, `.mkdn` | Marked + Highlight.js · GFM tables, task lists, callouts, frontmatter bar, relative images & sibling doc links, Outline sidebar, embedded Mermaid & PlantUML |
| **HTML** | `.html`, `.htm`, `.xhtml` | Native `WKWebView` · Local CSS, JS, and assets; auto-renders `.mermaid` blocks when a page lacks Mermaid |
| **Mermaid** | `.mmd`, `.mermaid` | Bundled Mermaid JS · Full-canvas pan/zoom, auto-fit, Light/Dark themes, SVG copy |
| **UML / PlantUML** | `.puml`, `.plantuml`, `.uml`, `.iuml`, `.wsd` | Local PlantUML via headless Java + Graphviz `dot` (with automatic Smetana fallback) · SHA-256 SVG cache, `-darkmode`, bare-snippet auto-wrapping |

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘O` | Open file |
| `⌘R` | Reload (files also auto-reload on save) |
| `⌘F` | Find in document |
| `⌘⇧O` | Toggle Outline sidebar (Markdown) |
| `⌘⇧S` | Toggle raw source view |
| `⌘⇧T` | Cycle theme (System / Light / Dark) |
| `⌘=` / `⌘-` / `⌘0` | Zoom in / out / reset & fit |
| `⌘E` | Export PDF |
| `⌘P` | Print |

## Quick Start

### Prerequisites

- macOS 14+ and Xcode
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), [PlantUML](https://plantuml.com), [Graphviz](https://graphviz.org), and Java (for local UML rendering)

```bash
brew install xcodegen plantuml graphviz
```

### Build & Install

```bash
git clone https://github.com/emre-t808/vellum.git
cd vellum
bash scripts/setup-vendor.sh   # fetches marked, mermaid, highlight.js & copies plantuml.jar
bash scripts/install-app.sh    # builds Release Vellum.app and installs to /Applications
```

To build without installing into `/Applications`:

```bash
bash scripts/build-app.sh
open -a build/Vellum.app Samples/showcase.md
```

### Set as Default App for `.md` Files

In Finder, right-click any `.md` file → **Get Info** (`⌘I`) → **Open with:** → **Vellum** → **Change All…**.

## Tests

```bash
xcodebuild -project Vellum.xcodeproj -scheme Vellum -derivedDataPath build/DerivedData test
```

The test suite covers format detection, Markdown/YAML/UML fence preprocessing, PlantUML normalization, real SVG rendering & caching, and end-to-end hosted SwiftUI + `WKWebView` integration checks.

## Brand Assets

App Store icons, macOS `.icns`, web favicons, SVGs, and social media banners live under [`Brand/`](Brand/README.md). Regenerate them with:

```bash
swift scripts/generate-brand-assets.swift
```

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 Emre Tuncbilek.
