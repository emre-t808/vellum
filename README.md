# Vellum

A minimalist, offline-first native macOS viewer for **Markdown**, **HTML**, **Mermaid**, and **UML (PlantUML)**.

## Supported Formats

| Format | Extensions | Notes |
| :--- | :--- | :--- |
| Markdown | `.md`, `.markdown`, `.mdown`, `.mkd`, `.mkdn` | GFM tables, task lists, callouts, YAML frontmatter pills, syntax highlighting, relative images & links, embedded Mermaid and PlantUML blocks |
| HTML | `.html`, `.htm`, `.xhtml` | Native `WKWebView` rendering with local CSS/JS/assets; auto-renders `.mermaid` blocks when a page lacks Mermaid |
| Mermaid | `.mmd`, `.mermaid` | Full-canvas interactive pan/zoom stage with auto-fit, light/dark themes, and SVG copy |
| UML | `.puml`, `.plantuml`, `.uml`, `.iuml`, `.wsd` | Local PlantUML via headless Java + Graphviz `dot` (with automatic Smetana fallback), SHA-256 SVG caching, dark mode, auto-wrapping bare snippets |

## Keyboard Shortcuts

- `⌘O` — Open file
- `⌘R` — Reload (live-reloads automatically on save)
- `⌘F` — Find in document
- `⌘⇧O` — Toggle Outline sidebar (Markdown)
- `⌘⇧S` — Toggle raw source view
- `⌘⇧T` — Cycle theme (System / Light / Dark)
- `⌘=` / `⌘-` / `⌘0` — Zoom in / out / reset & fit
- `⌘E` — Export PDF
- `⌘P` — Print

## Build, Install & Run

Requires Xcode, `xcodegen`, `plantuml`, `graphviz`, and Java.

```bash
bash scripts/setup-vendor.sh   # fetches marked, mermaid, highlight.js & copies plantuml.jar
bash scripts/build-app.sh      # generates Vellum.xcodeproj and builds build/Vellum.app
bash scripts/install-app.sh    # builds and installs /Applications/Vellum.app
open -a /Applications/Vellum.app Samples/showcase.md
```

## Tests

```bash
xcodebuild -project Vellum.xcodeproj -scheme Vellum -derivedDataPath build/DerivedData test
```
