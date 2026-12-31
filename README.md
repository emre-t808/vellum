<p align="center">
  <img src="Brand/app-icons/macos-squircle-512.png" alt="Vellum App Icon" width="112" height="112" />
</p>

<h1 align="center">Vellum</h1>

<p align="center">
  The instant, offline-first macOS reader for <strong>Markdown</strong>, <strong>LaTeX</strong>, <strong>HTML</strong>, <strong>diagrams</strong>, <strong>notebooks</strong>, and <strong>data files</strong>.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Version-2.0.0-DF6337?style=flat-square" alt="Version 2.0.0" />
  <img src="https://img.shields.io/badge/macOS-14%2B-2A332D?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0-DF6337?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/License-MIT-E1A940?style=flat-square" alt="MIT License" />
  <img src="https://img.shields.io/badge/Rendering-100%25%20Offline-2A332D?style=flat-square" alt="100% Offline" />
</p>

<p align="center">
  <img src="docs/screenshots/showcase-light.png" alt="Vellum Markdown Reader with Outline Sidebar" width="96%" />
</p>

---

## Feature Showcase

### Paper Theme, Offline KaTeX Math & Active Recall Study Mode
Switch between **System**, **Light**, warm **Paper (Sepia)**, and **Dark** themes live (`⌘⇧T`). Equations render 100% offline with KaTeX (click any equation to copy raw LaTeX). Toggle **Study / Active Recall Mode (`⌘⇧L`)** to mask `{{c1::cloze}}` cards inline and export Anki TSV decks.

<p align="center">
  <img src="docs/screenshots/study-paper.png" alt="Vellum Paper Theme with Study Mode, KaTeX Math, and Graphviz DOT" width="96%" />
</p>

### Embedded & Standalone Diagrams (Mermaid, PlantUML, Graphviz DOT, Vega-Lite)
Fenced `mermaid`, `uml`/`puml`/`plantuml`, `dot`/`graphviz`, `d2`, and `vega-lite` blocks render inline with zoom, lightbox expand, SVG copy, and 2× Retina PNG export. Standalone diagram files open on an interactive dot-grid pan/zoom canvas with auto-fit and background switcher.

<p align="center">
  <img src="docs/screenshots/diagrams-dark.png" alt="Embedded Mermaid and PlantUML Sequence Diagrams in Dark Mode" width="96%" />
</p>

| Standalone PlantUML Canvas | Offline Vega-Lite Charts |
| :---: | :---: |
| ![Standalone PlantUML Canvas](docs/screenshots/standalone-uml.png) | ![Offline Vega-Lite Chart](docs/screenshots/vegalite-chart.png) |

### Folder Contact Sheet & Batch Workflows
Open any folder with `⌘O`, `vellum .`, or press **`⌘G`** to browse supported documents visually with category filters, search, reading times, and multi-file **Batch Export** (Portable HTML, Merged HTML Dossier, Paginated PDFs, or Diagram SVG packs).

<p align="center">
  <img src="docs/screenshots/contact-sheet.png" alt="Vellum Folder Contact Sheet" width="96%" />
</p>

### Developer, Notebook & AI Eval Formats
Read-only zero-kernel Jupyter notebooks, AI chat/eval trajectory inspection with collapsible thinking & tool calls, sortable CSV/TSV tables with automatic numeric column stats, and syntax-colored unified diffs.

| Jupyter Notebooks (`.ipynb`) | AI Chat & Eval Traces (`.jsonl`) |
| :---: | :---: |
| ![Jupyter Notebook Viewer](docs/screenshots/notebook-ipynb.png) | ![AI Eval Trajectory Viewer](docs/screenshots/ai-eval-jsonl.png) |

| Sortable CSV / TSV Data (`.csv`, `.tsv`) | Unified Diffs (`.diff`, `.patch`) |
| :---: | :---: |
| ![CSV Table Viewer](docs/screenshots/csv-table.png) | ![Unified Diff Viewer](docs/screenshots/unified-diff.png) |

---

## Supported Formats

| Format | Extensions | Engine & Highlights |
| :--- | :--- | :--- |
| **Markdown** | `.md`, `.markdown`, `.mdown`, `.mkd`, `.mkdn` | Marked + Highlight.js + **KaTeX** + **DOMPurify** · GFM tables, interactive task checkboxes (saved back to disk), callouts, frontmatter pills, Outline sidebar, embedded Mermaid / PlantUML / Graphviz DOT / D2 / Vega-Lite |
| **HTML** | `.html`, `.htm`, `.xhtml` | Native `WKWebView` · Local CSS, JS, and assets; auto-renders `.mermaid` blocks |
| **Jupyter Notebooks** | `.ipynb` | Read-only zero-kernel viewer · Markdown + KaTeX cells, highlighted code, stream/error/HTML/image outputs |
| **JSON & JSONL** | `.json`, `.jsonl`, `.ndjson` | Collapsible filterable JSON tree; auto-detects AI chat/eval trajectories (`role`/`content`/`thinking`/`tool_calls`) with Conversation & Raw toggle |
| **CSV / TSV** | `.csv`, `.tsv` | Sortable, filterable table with numeric column stats & Copy as Markdown Table |
| **Unified Diff** | `.diff`, `.patch` | Collapsible file cards, clean line numbers, `+`/`−` stats |
| **Mermaid** | `.mmd`, `.mermaid` | Bundled Mermaid JS (`strict` security) · Pan/zoom dot-grid canvas, background switcher, SVG & 2× PNG export |
| **PlantUML / UML** | `.puml`, `.plantuml`, `.uml`, `.iuml`, `.wsd` | Local PlantUML + Graphviz (Smetana fallback) · **Disk-persisted SHA-256 SVG cache**, `-darkmode` |
| **Graphviz DOT** | `.dot`, `.gv` | Local `dot` CLI with dark-mode styling & disk cache |
| **D2** | `.d2` | Local `d2` CLI (optional: `brew install d2`) with theme support & disk cache |
| **Vega-Lite** | `.vl.json`, `.vg.json` | Bundled Vega / Vega-Lite / Vega-Embed rendered offline as SVG |
| **SVG** | `.svg` | Sanitized pan/zoom inspector with dimensions pill, Grid/Light/Dark/Checker backgrounds, 2× PNG copy/save |

## Highlights

- **IrfanView-style folder workflows**: Browse sibling files with `⌥←` / `⌥→`, navigate link history with `⌘[` / `⌘]`, open a **Folder Contact Sheet (`⌘G`)**, and **Batch Export** folders to Portable HTML, Merged HTML Dossier, Paginated PDFs, or SVG diagram packs.
- **Clipboard Renderer (`⌘⇧V`) & Menu Bar Helper**: Copy Markdown, JSON, CSV, diff, Mermaid, or PlantUML from anywhere and render it immediately.
- **`vellum` CLI Tool**: `vellum README.md`, `vellum .`, `vellum --clipboard`, or `git diff | vellum` (install via **File → Install 'vellum' CLI…** or `scripts/install-app.sh`).
- **Quick Look Extension**: Press Spacebar in Finder on `.md`, `.mmd`, `.puml`, `.ipynb`, `.jsonl`, `.csv`, `.diff`, `.dot`, or `.d2` files.
- **Reading, Study & Presentation Modes**:
  - **Paper / Sepia theme**, Typography switcher (Sans / Serif / Monospace / Accessible Dyslexic), **Hide Code Blocks** clean view, reading progress bar, **Read Aloud** (`AVSpeechSynthesizer`).
  - **Presentation Mode (`⌘⇧P`)**: Turn any Markdown doc into keyboard-navigated slides split on `---` or `##`.
  - **Study / Active Recall Mode (`⌘⇧L`)**: Mask `{{c1::cloze}}` tokens and `<details>` flashcards inline, plus **Export Anki TSV**.
- **Exports**: **Copy Rich Text (`⌘⇧C`)** with diagrams rasterized to inline PNGs (great for Google Docs, Gmail, Word, Slack), **Paginated PDF (`⌘E`)**, **Portable Single-File HTML (`⌘⇧E`)**, and 2× Retina PNG diagram export.
- **Source Quick Edit**: Toggle Source (`⌘⇧S`) with line numbers and inline **Edit → Save** (`⌘S`).
- **Float Window on Top**: Pin Vellum beside your terminal or coding agent.

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘N` / `⌘O` | New Window / Open file or folder |
| `⌘⇧V` | Render clipboard contents |
| `⌘G` | Toggle Folder Contact Sheet |
| `⌥←` / `⌥→` | Previous / Next file in folder |
| `⌘[` / `⌘]` | History Back / Forward |
| `⌘R` | Reload (files also auto-reload on save) |
| `⌘F` | Find in document (with match counter) |
| `⌘⇧O` | Toggle Outline sidebar |
| `⌘⇧S` | Toggle Source view (with Quick Edit) |
| `⌘⇧T` | Cycle theme (System / Light / Paper / Dark) |
| `⌘⇧P` | Toggle Presentation Mode |
| `⌘⇧L` | Toggle Study / Active Recall Mode |
| `⌘⇧C` | Copy Rich Text (with PNG diagrams) |
| `⌘E` / `⌘⇧E` | Export Paginated PDF / Portable Single-File HTML |
| `⌘=` / `⌘-` / `⌘0` | Zoom in / out / reset & fit |
| `⌘P` | Print |

## Installation

### Download from GitHub Releases
Download the latest `Vellum-<version>.dmg` from [GitHub Releases](https://github.com/emre-t808/vellum/releases), drag **Vellum.app** into **Applications**, and install the CLI via **File → Install 'vellum' CLI…**. Official releases include **Sparkle 2** automatic updates (**Vellum → Check for Updates…**).

### Homebrew Cask
```bash
brew install --cask emre-t808/tap/vellum
```

### Build from Source

```bash
brew install xcodegen plantuml graphviz   # optional: brew install d2
bash scripts/setup-vendor.sh             # vendors marked, mermaid, hljs, katex, dompurify, vega, plantuml.jar
bash scripts/install-app.sh              # builds Release Vellum.app, installs to /Applications & links `vellum` CLI
```

For packaging `.dmg` releases, Sparkle EdDSA signing, and Homebrew Cask publishing, see [docs/RELEASING.md](docs/RELEASING.md).

## Tests

```bash
xcodegen generate
xcodebuild -project Vellum.xcodeproj -scheme Vellum -derivedDataPath build/DerivedData test
```

## Author

Built by **Emre Tuncbilek**, a people and culture leader who builds, based in London, United Kingdom. More at [emretuncbilek.com](https://emretuncbilek.com) and [LinkedIn](https://www.linkedin.com/in/emretuncbilek).

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 Emre Tuncbilek.
