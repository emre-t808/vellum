---
title: Vellum Showcase
author: Vellum
version: "2.0"
formats: MD · Math · Mermaid · UML · DOT · Data
---

# Vellum Rendering Showcase

A single, calm macOS reader for **Markdown**, **LaTeX**, **HTML**, **Mermaid**, **PlantUML**, **Graphviz**, **notebooks**, and **data files** — rendered 100% locally and offline.

> [!TIP]
> Hover over any code block or diagram card to reveal zoom, expand, copy, PNG export, and lightbox controls. Press `⌘⇧T` to cycle **System**, **Light**, **Paper**, and **Dark** themes live.

## Typography & Tables

| Format | Extensions | Engine | Offline |
| :--- | :--- | :--- | :---: |
| Markdown | `.md`, `.markdown`, `.mdown` | Marked + Highlight.js | Yes |
| HTML | `.html`, `.htm`, `.xhtml` | Native WKWebView | Yes |
| Mermaid | `.mmd`, `.mermaid`, fenced | Bundled Mermaid JS | Yes |
| UML | `.puml`, `.plantuml`, `.uml`, `.wsd` | Local PlantUML + Graphviz | Yes |

### Launch Checklist

- [x] Offline Markdown with GFM tables, task lists, and callouts
- [x] Syntax-highlighted code blocks with hover Copy button
- [x] Embedded Mermaid diagrams with Light/Dark theming
- [x] Embedded PlantUML diagrams with SHA-256 SVG caching
- [ ] Drop your own file anywhere on the window to try it

## Syntax Highlighting

```swift
import Foundation

struct DiagramCache {
  private var entries: [String: String] = [:]

  mutating func store(svg: String, forKey key: String) {
    entries[key] = svg
  }

  func fetch(forKey key: String) -> String? {
    entries[key]
  }
}
```

## Embedded Mermaid Graph

```mermaid
flowchart LR
  File["Local File\n(.md / .html / .mmd / .puml)"] --> Detect["DocumentKind.detect()"]
  Detect --> MD["Markdown Preprocessor"]
  Detect --> HTML["Direct WKWebView"]
  Detect --> MMD["Mermaid Stage"]
  Detect --> UML["PlantUML Actor"]
  MD --> Marked["Marked + Highlight.js"]
  MD --> MMD
  MD --> UML
  Marked --> View["Minimalist Reader"]
  MMD --> View
  UML --> View
  HTML --> View
```

## Embedded UML Sequence Diagram

```plantuml
@startuml
actor Reader
participant "Vellum App" as App
participant "WKWebView" as Web
participant "PlantUML Actor" as UML

Reader -> App: Open showcase.md
App -> App: Extract frontmatter & UML fences
App -> Web: Push Markdown payload
par Render diagrams
  Web -> Web: Render Mermaid to SVG
else Local PlantUML
  App -> UML: Render block (SHA-256 cached)
  UML --> App: SVG markup
  App -> Web: setEmbeddedUML(id, svg)
end
Web --> Reader: Calm, interactive document
@enduml
```

## Embedded UML Class Diagram

```uml
class DocumentModel {
  +fileURL: URL?
  +kind: DocumentKind?
  +zoomScale: Double
  +open(url: URL)
  +reload(preserveScroll: Bool)
}

class PlantUMLRenderer <<actor>> {
  -cache: [String: RenderResult]
  +render(source: String, isDarkMode: Bool)
  +renderBatch(blocks: [EmbeddedUMLBlock])
}

class VellumSchemeHandler {
  +documentDirectory: URL?
  +webView(start: WKURLSchemeTask)
}

DocumentModel --> PlantUMLRenderer : renders via
DocumentModel ..> VellumSchemeHandler : serves assets
```

---

## Math & Active Recall

Inline math like $E = mc^2$ and scaled dot-product attention render natively offline with **KaTeX** — click any equation to copy raw LaTeX:

$$
\mathrm{Attention}(Q, K, V) = \mathrm{softmax}\!\left(\frac{QK^\top}{\sqrt{d_k}}\right)V
$$

> [!TIP]
> Press `⌘⇧L` for **Study / Recall Mode** to mask cloze cards like: Vellum persists rendered SVGs using a {{c1::SHA-256 disk cache}} under the macOS caches directory. Press `⌘⇧P` to launch **Presentation Mode**!

## Embedded Graphviz DOT

```dot
digraph Vellum {
  rankdir=LR;
  node [shape=box, style=rounded];
  File -> Detect -> Renderer;
  Renderer -> Reader;
  Renderer -> QuickLook;
}
```

> [!NOTE]
> Relative links to sibling `.md`, `.html`, `.mmd`, and `.puml` files open right inside Vellum, and external `https://` links open in your default browser.
