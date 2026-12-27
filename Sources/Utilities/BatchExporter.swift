import AppKit
import Foundation
import WebKit

enum BatchExportFormat: String, CaseIterable, Identifiable, Sendable {
  case portableHTML
  case mergedDossier
  case paginatedPDF
  case diagramSVGs

  var id: String { rawValue }

  var label: String {
    switch self {
    case .portableHTML: "Portable HTML (per file)"
    case .mergedDossier: "Merged HTML Dossier"
    case .paginatedPDF: "Paginated PDF (per file)"
    case .diagramSVGs: "Diagram Assets (SVG)"
    }
  }
}

@MainActor
enum BatchExporter {
  static func export(
    urls: [URL],
    format: BatchExportFormat,
    outputDirectory: URL,
    isDarkMode: Bool,
    onProgress: @escaping @MainActor (Int, Int, String) -> Void
  ) async throws -> Int {
    let fm = FileManager.default
    try fm.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

    var exportedCount = 0
    let total = urls.count

    switch format {
    case .diagramSVGs:
      for (idx, url) in urls.enumerated() {
        onProgress(idx + 1, total, url.lastPathComponent)
        guard let text = try? DocumentModel.readTextFile(at: url) else { continue }
        let kind = DocumentKind.detect(url: url, content: text)
        let base = url.deletingPathExtension().lastPathComponent
        switch kind {
        case .svg:
          try Data(text.utf8).write(to: outputDirectory.appendingPathComponent("\(base).svg"), options: .atomic)
          exportedCount += 1
        case .uml:
          let res = await PlantUMLRenderer.shared.render(source: text, isDarkMode: isDarkMode)
          if let svg = res.svg {
            try Data(svg.utf8).write(to: outputDirectory.appendingPathComponent("\(base).svg"), options: .atomic)
            exportedCount += 1
          }
        case .graphviz:
          let res = await GraphvizRenderer.shared.render(source: text, isDarkMode: isDarkMode)
          if let svg = res.svg {
            try Data(svg.utf8).write(to: outputDirectory.appendingPathComponent("\(base).svg"), options: .atomic)
            exportedCount += 1
          }
        case .d2:
          let res = await D2Renderer.shared.render(source: text, isDarkMode: isDarkMode)
          if let svg = res.svg {
            try Data(svg.utf8).write(to: outputDirectory.appendingPathComponent("\(base).svg"), options: .atomic)
            exportedCount += 1
          }
        case .markdown:
          let pre = MarkdownPreprocessor.preprocess(text)
          let uml = await PlantUMLRenderer.shared.renderBatch(pre.umlBlocks, isDarkMode: isDarkMode)
          for (id, res) in uml {
            if let svg = res.svg {
              try Data(svg.utf8).write(to: outputDirectory.appendingPathComponent("\(base)-\(id).svg"), options: .atomic)
              exportedCount += 1
            }
          }
          let dot = await GraphvizRenderer.shared.renderBatch(pre.dotBlocks, isDarkMode: isDarkMode)
          for (id, res) in dot {
            if let svg = res.svg {
              try Data(svg.utf8).write(to: outputDirectory.appendingPathComponent("\(base)-\(id).svg"), options: .atomic)
              exportedCount += 1
            }
          }
          let d2 = await D2Renderer.shared.renderBatch(pre.d2Blocks, isDarkMode: isDarkMode)
          for (id, res) in d2 {
            if let svg = res.svg {
              try Data(svg.utf8).write(to: outputDirectory.appendingPathComponent("\(base)-\(id).svg"), options: .atomic)
              exportedCount += 1
            }
          }
        default:
          break
        }
      }

    case .mergedDossier:
      var sections: [String] = []
      var tocLinks: [String] = []
      for (idx, url) in urls.enumerated() {
        onProgress(idx + 1, total, url.lastPathComponent)
        guard let text = try? DocumentModel.readTextFile(at: url) else { continue }
        let kind = DocumentKind.detect(url: url, content: text)
        let title = url.lastPathComponent
        let bodyHTML = await QuickLookHTMLBuilder.buildBodyFragment(text: text, kind: kind, title: title)
        tocLinks.append("<li><a href=\"#doc-\(idx)\">\(QuickLookHTMLBuilder.escapeHTML(title))</a></li>")
        sections.append("<section class=\"dossier-doc\" id=\"doc-\(idx)\"><h1 class=\"dossier-title\">\(QuickLookHTMLBuilder.escapeHTML(title))</h1>\(bodyHTML)</section>")
        exportedCount += 1
      }
      let html = """
      <!DOCTYPE html>
      <html lang="en">
      <head>
        <meta charset="utf-8" />
        <title>Vellum Dossier</title>
        <style>
          \(QuickLookHTMLBuilder.baseCSS)
          .dossier-toc { padding: 16px 20px; border: 1px solid var(--border); border-radius: 10px; background: var(--surface); margin-bottom: 32px; }
          .dossier-doc { page-break-before: always; padding-top: 12px; border-top: 1px solid var(--border); margin-top: 32px; }
          .dossier-title { font-size: 1.4em; color: var(--muted); }
        </style>
      </head>
      <body>
        <main class="ql-article">
          <h1>Merged Document Dossier</h1>
          <nav class="dossier-toc"><strong>Contents (\(exportedCount) files)</strong><ol>\(tocLinks.joined(separator: "\n"))</ol></nav>
          \(sections.joined(separator: "\n"))
        </main>
      </body>
      </html>
      """
      try Data(html.utf8).write(to: outputDirectory.appendingPathComponent("vellum-dossier.html"), options: .atomic)

    case .portableHTML:
      for (idx, url) in urls.enumerated() {
        onProgress(idx + 1, total, url.lastPathComponent)
        guard let text = try? DocumentModel.readTextFile(at: url) else { continue }
        let kind = DocumentKind.detect(url: url, content: text)
        let html = await QuickLookHTMLBuilder.buildDocument(text: text, kind: kind, title: url.lastPathComponent)
        let out = outputDirectory.appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".html")
        try Data(html.utf8).write(to: out, options: .atomic)
        exportedCount += 1
      }

    case .paginatedPDF:
      let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 820, height: 1060))
      let delegate = BatchNavDelegate()
      webView.navigationDelegate = delegate

      for (idx, url) in urls.enumerated() {
        onProgress(idx + 1, total, url.lastPathComponent)
        guard let text = try? DocumentModel.readTextFile(at: url) else { continue }
        let kind = DocumentKind.detect(url: url, content: text)
        let html = await QuickLookHTMLBuilder.buildDocument(text: text, kind: kind, title: url.lastPathComponent)

        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
          delegate.onFinish = {
            delegate.onFinish = nil
            cont.resume()
          }
          webView.loadHTMLString(html, baseURL: url.deletingLastPathComponent())
        }
        try? await Task.sleep(nanoseconds: 120_000_000)

        let out = outputDirectory.appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".pdf")
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = out
        info.topMargin = 42
        info.bottomMargin = 42
        info.leftMargin = 42
        info.rightMargin = 42
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        let op = webView.printOperation(with: info)
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        op.run()
        exportedCount += 1
      }
    }

    return exportedCount
  }
}

private final class BatchNavDelegate: NSObject, WKNavigationDelegate {
  var onFinish: (() -> Void)?
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    onFinish?()
  }
}
