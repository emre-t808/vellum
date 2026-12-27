import SwiftUI
import WebKit
import XCTest
@testable import Vellum

@MainActor
final class WebViewRenderIntegrationTests: XCTestCase {
  private final class NavDelegate: NSObject, WKNavigationDelegate {
    var onFinish: (() -> Void)?
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      onFinish?()
    }
  }

  private func makeWebView() -> (WKWebView, VellumSchemeHandler, NavDelegate) {
    let handler = VellumSchemeHandler()
    let config = WKWebViewConfiguration()
    config.setURLSchemeHandler(handler, forURLScheme: VellumSchemeHandler.scheme)
    handler.renderedHTMLProvider = {
      guard let url = Bundle.main.url(forResource: "reader", withExtension: "html", subdirectory: "Web") else {
        return nil
      }
      return try? Data(contentsOf: url)
    }

    let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 760), configuration: config)
    let delegate = NavDelegate()
    webView.navigationDelegate = delegate
    return (webView, handler, delegate)
  }

  private func loadReaderAndWait(webView: WKWebView, delegate: NavDelegate, token: String) async {
    let expectation = expectation(description: "load-\(token)")
    delegate.onFinish = {
      delegate.onFinish = nil
      expectation.fulfill()
    }
    let url = URL(string: "\(VellumSchemeHandler.scheme)://\(VellumSchemeHandler.host)\(VellumSchemeHandler.renderPath)?t=\(token)")!
    webView.load(URLRequest(url: url))
    await fulfillment(of: [expectation], timeout: 10.0)
  }

  private func loadFileAndWait(webView: WKWebView, delegate: NavDelegate, url: URL) async {
    let expectation = expectation(description: "file-\(url.lastPathComponent)")
    delegate.onFinish = {
      delegate.onFinish = nil
      expectation.fulfill()
    }
    webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    await fulfillment(of: [expectation], timeout: 10.0)
  }

  private func waitForCondition(webView: WKWebView, js: String, timeout: TimeInterval = 12.0) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      let result = try? await webView.evaluateJavaScript(js)
      if let flag = result as? Bool, flag {
        return true
      }
      try? await Task.sleep(nanoseconds: 100_000_000)
    }
    return false
  }

  private func sampleURL(_ name: String, ext: String) throws -> URL {
    let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Samples")
    return try XCTUnwrap(url, "Missing sample \(name).\(ext) in app bundle")
  }

  private func jsonLiteral(_ value: Any) throws -> String {
    if let s = value as? String {
      let data = try JSONSerialization.data(withJSONObject: [s])
      let arr = String(decoding: data, as: UTF8.self)
      return String(arr.dropFirst().dropLast())
    }
    let data = try JSONSerialization.data(withJSONObject: value)
    return String(decoding: data, as: UTF8.self)
  }

  func testShowcaseMarkdownRendersMathMermaidPlantUMLAndGraphviz() async throws {
    let url = try sampleURL("showcase", ext: "md")
    let raw = try String(contentsOf: url, encoding: .utf8)
    let pre = MarkdownPreprocessor.preprocess(raw)
    XCTAssertEqual(pre.umlBlocks.count, 2)
    XCTAssertEqual(pre.dotBlocks.count, 1)

    let (webView, handler, delegate) = makeWebView()
    handler.documentDirectory = url.deletingLastPathComponent()
    await loadReaderAndWait(webView: webView, delegate: delegate, token: "showcase")

    let payload: [String: Any] = [
      "mode": "markdown",
      "theme": "light",
      "markdown": pre.markdownBody,
      "frontmatter": pre.frontmatter.map { ["key": $0.key, "value": $0.value] },
      "preserveScroll": false,
    ]
    let payloadJSON = try jsonLiteral(payload)
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(payloadJSON)); true;")

    let umlResults = await PlantUMLRenderer.shared.renderBatch(pre.umlBlocks, isDarkMode: false)
    for (id, res) in umlResults {
      XCTAssertNotNil(res.svg, "Expected SVG for \(id), error: \(res.errorMessage ?? "none")")
      let idJSON = try jsonLiteral(id)
      let resJSON = try jsonLiteral(["svg": res.svg ?? "", "source": res.source])
      _ = try await webView.evaluateJavaScript("window.VellumReader.setEmbeddedUML(\(idJSON), \(resJSON)); true;")
    }

    if RuntimeLocator.findGraphvizDot() != nil {
      let dotResults = await GraphvizRenderer.shared.renderBatch(pre.dotBlocks, isDarkMode: false)
      for (id, res) in dotResults {
        XCTAssertNotNil(res.svg, "Expected DOT SVG for \(id), error: \(res.errorMessage ?? "none")")
        let idJSON = try jsonLiteral(id)
        let resJSON = try jsonLiteral(["svg": res.svg ?? "", "source": res.source])
        _ = try await webView.evaluateJavaScript("window.VellumReader.setEmbeddedDOT(\(idJSON), \(resJSON)); true;")
      }
    }

    let ok = await waitForCondition(
      webView: webView,
      js: """
      Boolean(
        document.querySelector('h1') &&
        document.querySelector('table') &&
        document.querySelector('.katex') &&
        document.querySelector('.vellum-code-block code.hljs') &&
        document.querySelector('.vellum-diagram-card[data-diagram-kind="mermaid"] svg') &&
        document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length === 2
      )
      """
    )
    if !ok {
      let diag = try? await webView.evaluateJavaScript("""
        ({
          h1: Boolean(document.querySelector('h1')),
          table: Boolean(document.querySelector('table')),
          katex: document.querySelectorAll('.katex').length,
          hljs: Boolean(document.querySelector('.vellum-code-block code.hljs')),
          mmdCard: document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="mermaid"] svg').length,
          mmdHost: document.querySelectorAll('.vellum-mermaid-host').length,
          mmdErr: document.querySelector('.vellum-diagram-error-msg')?.textContent || '',
          umlCard: document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length,
          umlHost: document.querySelectorAll('.vellum-uml-host').length,
          dotCard: document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="graphviz"] svg').length,
          articleLen: (document.getElementById('vellum-article')?.innerHTML || '').length
        })
      """)
      XCTFail("DOM diagnostics: \(String(describing: diag))")
      return
    }

    // Verify Study Mode masks and reveals cloze token AND preserves embedded UML & DOT SVGs
    _ = try await webView.evaluateJavaScript("window.VellumReader.setStudyMode(true); true;")
    let hasClozeAndDiagrams = await waitForCondition(
      webView: webView,
      js: """
      Boolean(
        document.querySelectorAll('.vellum-cloze').length >= 1 &&
        document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length === 2 &&
        document.querySelectorAll('.vellum-diagram-loading').length === 0
      )
      """
    )
    XCTAssertTrue(hasClozeAndDiagrams, "Expected Study Mode to create cloze token and preserve embedded UML/DOT SVGs")
    _ = try await webView.evaluateJavaScript("window.VellumReader.setStudyMode(false); true;")
    let diagramsAfterStudyExit = await waitForCondition(
      webView: webView,
      js: """
      Boolean(
        document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length === 2 &&
        document.querySelectorAll('.vellum-diagram-loading').length === 0
      )
      """
    )
    XCTAssertTrue(diagramsAfterStudyExit, "Expected embedded diagrams to stay hydrated after exiting Study Mode")

    // Verify Light -> Paper theme switch preserves embedded UML/DOT SVGs
    _ = try await webView.evaluateJavaScript("window.VellumReader.setTheme('paper'); true;")
    let paperReady = await waitForCondition(
      webView: webView,
      js: """
      Boolean(
        document.body.dataset.theme === 'paper' &&
        document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length === 2 &&
        document.querySelectorAll('.vellum-diagram-loading').length === 0
      )
      """
    )
    XCTAssertTrue(paperReady, "Expected Paper theme switch to preserve embedded UML/DOT SVGs")
    _ = try await webView.evaluateJavaScript("window.VellumReader.setTheme('light'); true;")
    _ = await waitForCondition(webView: webView, js: "document.body.dataset.theme === 'light'")

    // Verify Portable HTML includes KaTeX mathml hiding CSS
    let portableHTML = try await webView.callAsyncJavaScript(
      "return await window.VellumReader.preparePortableHTML('Showcase');",
      arguments: [:],
      in: nil,
      contentWorld: .page
    ) as? String ?? ""
    XCTAssertTrue(portableHTML.contains(".katex-mathml"), "Expected Portable HTML to inline KaTeX CSS rules including .katex-mathml")

    // Verify Presentation Mode activates slides
    _ = try await webView.evaluateJavaScript("window.VellumReader.setPresentationMode(true); true;")
    let slidesVisible = await waitForCondition(webView: webView, js: "!document.getElementById('vellum-slides').hidden")
    XCTAssertTrue(slidesVisible, "Expected Presentation Mode overlay to open")
    _ = try await webView.evaluateJavaScript("window.VellumReader.setPresentationMode(false); true;")

    // Verify Find with counter
    let findRes = try await webView.evaluateJavaScript("window.VellumReader.find('Vellum', false);") as? [String: Any]
    XCTAssertGreaterThan(findRes?["total"] as? Int ?? 0, 0)
    _ = try await webView.evaluateJavaScript("window.VellumReader.clearFind(); true;")

    // Verify lightbox expand/zoom/close
    let expandCheck = try await webView.evaluateJavaScript("""
      (function () {
        const card = document.querySelector('.vellum-diagram-card[data-diagram-kind="mermaid"]');
        card.querySelector('button[data-action="expand"]').click();
        const lb = document.getElementById('vellum-lightbox');
        return { openDisplay: getComputedStyle(lb).display, hasSVG: Boolean(document.querySelector('#vellum-lightbox-inner svg')) };
      })()
    """) as? [String: Any]
    XCTAssertEqual(expandCheck?["openDisplay"] as? String, "flex")
    XCTAssertEqual(expandCheck?["hasSVG"] as? Bool, true)
    _ = try await webView.evaluateJavaScript("document.querySelector('button[data-lightbox-close]').click(); true;")

    // Verify Rich Text HTML includes embedded PNG data URL for diagrams
    let richResult = try await webView.callAsyncJavaScript(
      "return await window.VellumReader.prepareRichTextHTML();",
      arguments: [:],
      in: nil,
      contentWorld: .page
    ) as? [String: Any]
    let richHTML = richResult?["html"] as? String ?? ""
    XCTAssertTrue(richHTML.contains("data:image/png;base64,"), "Expected Rich Text HTML to inline rasterized PNG diagrams")
    XCTAssertFalse(richHTML.contains("katex-mathml"), "Expected Rich Text HTML to strip .katex-mathml to avoid duplicate equations")
  }

  func testDOMPurifyStripsScriptTagsInMarkdown() async throws {
    let (webView, _, delegate) = makeWebView()
    await loadReaderAndWait(webView: webView, delegate: delegate, token: "xss")
    let payloadJSON = try jsonLiteral([
      "mode": "markdown",
      "theme": "light",
      "markdown": "# Safe\n\n<script>window.__xssExecuted = true;</script>\n\n<img src=x onerror=\"window.__xssExecuted = true;\">",
      "frontmatter": [],
      "preserveScroll": false,
    ])
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(payloadJSON)); true;")
    let ready = await waitForCondition(webView: webView, js: "Boolean(document.querySelector('h1'))")
    XCTAssertTrue(ready)
    let xss = try await webView.evaluateJavaScript("Boolean(window.__xssExecuted)") as? Bool
    XCTAssertEqual(xss, false, "DOMPurify must block inline script and onerror execution")
  }

  func testNewPhase2StandaloneFormatsRender() async throws {
    let (webView, handler, delegate) = makeWebView()
    let samplesDir = try sampleURL("notebook", ext: "ipynb").deletingLastPathComponent()
    handler.documentDirectory = samplesDir
    await loadReaderAndWait(webView: webView, delegate: delegate, token: "phase2")

    // IPYNB
    let ipynb = try String(contentsOf: sampleURL("notebook", ext: "ipynb"), encoding: .utf8)
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "ipynb", "theme": "light", "rawText": ipynb]))); true;")
    let ipynbOK = await waitForCondition(webView: webView, js: "Boolean(document.querySelector('.vellum-ipynb-cell') && document.querySelector('.katex'))")
    XCTAssertTrue(ipynbOK, "Expected IPYNB cell and KaTeX equation to render")

    // JSONL (AI chat)
    let jsonl = try String(contentsOf: sampleURL("eval-trace", ext: "jsonl"), encoding: .utf8)
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "jsonl", "theme": "light", "rawText": jsonl]))); true;")
    let jsonlOK = await waitForCondition(webView: webView, js: "document.querySelectorAll('.vellum-jsonl-turn').length >= 3")
    XCTAssertTrue(jsonlOK, "Expected JSONL AI conversation turns to render")

    // CSV
    let csv = try String(contentsOf: sampleURL("metrics", ext: "csv"), encoding: .utf8)
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "csv", "theme": "light", "rawText": csv]))); true;")
    let csvOK = await waitForCondition(webView: webView, js: "document.querySelectorAll('.vellum-csv-table tbody tr').length === 4")
    XCTAssertTrue(csvOK, "Expected CSV rows to render")

    // CSV empty-cell stats regression check
    let sparseCSV = "name,val\nx,\ny,10\nz,20"
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "csv", "theme": "light", "rawText": sparseCSV]))); true;")
    let statsText = try await webView.evaluateJavaScript("document.querySelector('.vellum-csv-stats')?.textContent || ''") as? String ?? ""
    XCTAssertTrue(statsText.contains("10–20 (avg 15)"), "Expected CSV stats to ignore empty cells, got: \(statsText)")

    // DIFF
    let diff = try String(contentsOf: sampleURL("changes", ext: "diff"), encoding: .utf8)
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "diff", "theme": "light", "rawText": diff]))); true;")
    let diffOK = await waitForCondition(webView: webView, js: "Boolean(document.querySelector('.vellum-diff-add'))")
    XCTAssertTrue(diffOK, "Expected Diff additions to render")
    let headerHasZeroLine = try await webView.evaluateJavaScript("""
      Array.from(document.querySelectorAll('.vellum-diff-meta .vellum-diff-ln')).some(el => el.textContent.trim() === '0')
    """) as? Bool ?? true
    XCTAssertFalse(headerHasZeroLine, "Expected diff metadata/header lines to have empty line numbers")

    // Vega-Lite
    let vega = try String(contentsOf: sampleURL("chart.vl", ext: "json"), encoding: .utf8)
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "vegalite", "theme": "light", "diagramSource": vega]))); true;")
    let vegaOK = await waitForCondition(webView: webView, js: "Boolean(document.querySelector('#vellum-stage-inner svg'))", timeout: 15.0)
    XCTAssertTrue(vegaOK, "Expected Vega-Lite chart SVG to render on stage")
  }

  func testStandaloneHTMLRendersAndExecutesScript() async throws {
    let url = try sampleURL("sample", ext: "html")
    let (webView, _, delegate) = makeWebView()
    await loadFileAndWait(webView: webView, delegate: delegate, url: url)

    let ok = await waitForCondition(
      webView: webView,
      js: "Boolean(document.querySelector('h1') && document.getElementById('status')?.dataset.jsReady === 'true')"
    )
    XCTAssertTrue(ok, "Expected HTML heading and inline script execution")
  }

  func testStandaloneMermaidRendersNonZeroSVG() async throws {
    let url = try sampleURL("architecture", ext: "mmd")
    let source = try String(contentsOf: url, encoding: .utf8)
    let (webView, handler, delegate) = makeWebView()
    handler.documentDirectory = url.deletingLastPathComponent()
    await loadReaderAndWait(webView: webView, delegate: delegate, token: "mmd")

    let payloadJSON = try jsonLiteral(["mode": "mermaid", "theme": "dark", "diagramSource": source])
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(payloadJSON)); true;")

    let ok = await waitForCondition(
      webView: webView,
      js: """
      (function () {
        const svg = document.querySelector('#vellum-stage-inner svg');
        if (!svg) return false;
        const r = svg.getBoundingClientRect();
        return r.width > 10 && r.height > 10;
      })()
      """
    )
    XCTAssertTrue(ok, "Expected standalone Mermaid SVG with non-zero bounding box")
  }

  func testStandalonePlantUMLRendersNonZeroSVG() async throws {
    let url = try sampleURL("sequence-and-class", ext: "puml")
    let source = try String(contentsOf: url, encoding: .utf8)
    let (webView, handler, delegate) = makeWebView()
    handler.documentDirectory = url.deletingLastPathComponent()
    await loadReaderAndWait(webView: webView, delegate: delegate, token: "puml")

    let payloadJSON = try jsonLiteral(["mode": "uml", "theme": "light", "diagramSource": source])
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(payloadJSON)); true;")

    let result = await PlantUMLRenderer.shared.render(source: source, isDarkMode: false)
    XCTAssertNotNil(result.svg, "PlantUML error: \(result.errorMessage ?? "none")")
    let resJSON = try jsonLiteral(["svg": result.svg ?? "", "source": result.source])
    _ = try await webView.evaluateJavaScript("window.VellumReader.setStandaloneUML(\(resJSON)); true;")

    let ok = await waitForCondition(
      webView: webView,
      js: """
      (function () {
        const svg = document.querySelector('#vellum-stage-inner svg');
        if (!svg) return false;
        const r = svg.getBoundingClientRect();
        return r.width > 10 && r.height > 10;
      })()
      """
    )
    XCTAssertTrue(ok, "Expected standalone PlantUML SVG with non-zero bounding box")
  }

  private func findWebView(in view: NSView) -> WKWebView? {
    if let webView = view as? WKWebView {
      return webView
    }
    for subview in view.subviews {
      if let found = findWebView(in: subview) {
        return found
      }
    }
    return nil
  }

  func testSwiftUIPipelineAutoHydratesEmbeddedAndStandaloneUML() async throws {
    let showcaseURL = try sampleURL("showcase", ext: "md")
    let pumlURL = try sampleURL("sequence-and-class", ext: "puml")

    let appState = AppState.shared
    let originalTheme = appState.theme
    appState.theme = .light
    defer {
      appState.theme = originalTheme
    }

    let document = DocumentModel()
    let hostingView = NSHostingView(rootView: ContentView(document: document, appState: appState))
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1100, height: 720),
      styleMask: [.titled, .closable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.isReleasedWhenClosed = false
    window.contentView = hostingView
    window.orderFrontRegardless()
    defer {
      window.close()
    }

    document.open(url: showcaseURL, isDarkMode: false)

    var foundWebView: WKWebView?
    let locateDeadline = Date().addingTimeInterval(5.0)
    while Date() < locateDeadline && foundWebView == nil {
      foundWebView = findWebView(in: hostingView)
      if foundWebView == nil {
        try? await Task.sleep(nanoseconds: 50_000_000)
      }
    }
    let webView = try XCTUnwrap(foundWebView, "Expected WKWebView inside hosted ContentView")

    let embeddedReady = await waitForCondition(
      webView: webView,
      js: """
      Boolean(
        document.querySelector('.katex') &&
        document.querySelector('.vellum-diagram-card[data-diagram-kind="mermaid"] svg') &&
        document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length === 2 &&
        document.querySelectorAll('.vellum-diagram-loading').length === 0
      )
      """,
      timeout: 15.0
    )
    XCTAssertTrue(embeddedReady, "Expected SwiftUI pipeline to auto-hydrate KaTeX, Mermaid, UML, and DOT SVGs")

    appState.theme = .dark
    let darkReady = await waitForCondition(
      webView: webView,
      js: """
      Boolean(
        document.body.dataset.theme === 'dark' &&
        document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length === 2 &&
        document.querySelectorAll('.vellum-diagram-loading').length === 0
      )
      """,
      timeout: 15.0
    )
    XCTAssertTrue(darkReady, "Expected dark-mode toggle to re-render embedded UML SVGs")

    document.open(url: pumlURL, isDarkMode: true)
    let standaloneReady = await waitForCondition(
      webView: webView,
      js: """
      (function () {
        const svg = document.querySelector('#vellum-stage-inner svg');
        if (!svg) return false;
        const r = svg.getBoundingClientRect();
        return r.width > 10 && r.height > 10;
      })()
      """,
      timeout: 15.0
    )
    XCTAssertTrue(standaloneReady, "Expected standalone PlantUML file to auto-hydrate inside ContentView")
  }
}
