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

  func testShowcaseMarkdownRendersHeadingTableCodeMermaidAndPlantUML() async throws {
    let url = try sampleURL("showcase", ext: "md")
    let raw = try String(contentsOf: url, encoding: .utf8)
    let pre = MarkdownPreprocessor.preprocess(raw)
    XCTAssertEqual(pre.umlBlocks.count, 2)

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

    let ok = await waitForCondition(
      webView: webView,
      js: """
      Boolean(
        document.querySelector('h1') &&
        document.querySelector('table') &&
        document.querySelector('.vellum-code-block code.hljs') &&
        document.querySelector('.vellum-diagram-card[data-diagram-kind="mermaid"] svg') &&
        document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length === 2
      )
      """
    )
    XCTAssertTrue(ok, "Expected heading, table, highlighted code, Mermaid SVG, and 2 UML SVGs in DOM")

    // Verify lightbox and standalone stage are hidden on load and nothing blocks the document.
    let overlayCheck = try await webView.evaluateJavaScript("""
      (function () {
        const lb = document.getElementById('vellum-lightbox');
        const stage = document.getElementById('vellum-stage');
        const hit = document.elementFromPoint(500, 300);
        return {
          lightboxDisplay: getComputedStyle(lb).display,
          stageDisplay: getComputedStyle(stage).display,
          hitInsideLightbox: Boolean(hit && hit.closest('#vellum-lightbox'))
        };
      })()
    """) as? [String: Any]
    XCTAssertEqual(overlayCheck?["lightboxDisplay"] as? String, "none")
    XCTAssertEqual(overlayCheck?["stageDisplay"] as? String, "none")
    XCTAssertEqual(overlayCheck?["hitInsideLightbox"] as? Bool, false)

    // Capture a visual snapshot to verify clean rendering with no blocking overlay.
    let snapshotConfig = WKSnapshotConfiguration()
    snapshotConfig.rect = webView.bounds
    let snapshotImage: NSImage = try await withCheckedThrowingContinuation { continuation in
      webView.takeSnapshot(with: snapshotConfig) { image, error in
        if let error {
          continuation.resume(throwing: error)
        } else if let image {
          continuation.resume(returning: image)
        } else {
          continuation.resume(throwing: NSError(domain: "VellumTest", code: 1))
        }
      }
    }
    if let tiff = snapshotImage.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:])
    {
      try? png.write(to: URL(fileURLWithPath: "/tmp/vellum-showcase-snapshot.png"))
    }

    // Verify expand opens the lightbox with an SVG, zoom-in updates zoom label, and close hides it again.
    let expandCheck = try await webView.evaluateJavaScript("""
      (function () {
        const card = document.querySelector('.vellum-diagram-card[data-diagram-kind="mermaid"]');
        const expandBtn = card.querySelector('button[data-action="expand"]');
        expandBtn.click();
        const lb = document.getElementById('vellum-lightbox');
        return {
          openDisplay: getComputedStyle(lb).display,
          hasSVG: Boolean(document.querySelector('#vellum-lightbox-inner svg')),
          initialZoom: document.getElementById('vellum-lightbox-zoom').textContent
        };
      })()
    """) as? [String: Any]
    XCTAssertEqual(expandCheck?["openDisplay"] as? String, "flex")
    XCTAssertEqual(expandCheck?["hasSVG"] as? Bool, true)

    let zoomedCheck = try await webView.evaluateJavaScript("""
      (function () {
        const lb = document.getElementById('vellum-lightbox');
        const zoomBefore = document.getElementById('vellum-lightbox-zoom').textContent;
        lb.querySelector('button[data-lightbox-action="zoom-in"]').click();
        const zoomAfter = document.getElementById('vellum-lightbox-zoom').textContent;
        lb.querySelector('button[data-lightbox-close]').click();
        return {
          zoomBefore: zoomBefore,
          zoomAfter: zoomAfter,
          closedDisplay: getComputedStyle(lb).display,
          innerCleared: document.getElementById('vellum-lightbox-inner').innerHTML === ''
        };
      })()
    """) as? [String: Any]
    XCTAssertNotEqual(zoomedCheck?["zoomBefore"] as? String, zoomedCheck?["zoomAfter"] as? String)
    XCTAssertEqual(zoomedCheck?["closedDisplay"] as? String, "none")
    XCTAssertEqual(zoomedCheck?["innerCleared"] as? Bool, true)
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
      contentRect: NSRect(x: 0, y: 0, width: 1000, height: 800),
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
        document.querySelector('.vellum-diagram-card[data-diagram-kind="mermaid"] svg') &&
        document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length === 2 &&
        document.querySelectorAll('.vellum-diagram-loading').length === 0
      )
      """,
      timeout: 15.0
    )
    XCTAssertTrue(embeddedReady, "Expected SwiftUI pipeline to auto-hydrate Mermaid and 2 UML SVGs")

    // Scroll to the first embedded UML diagram and capture snapshot for visual inspection.
    _ = try? await webView.evaluateJavaScript("""
      const el = document.querySelector('.vellum-diagram-card[data-diagram-kind="uml"]');
      if (el) el.scrollIntoView({ behavior: 'instant', block: 'center' });
    """)
    try? await Task.sleep(nanoseconds: 250_000_000)
    let snapConfig = WKSnapshotConfiguration()
    snapConfig.rect = webView.bounds
    if let img = try? await withCheckedThrowingContinuation({ (cont: CheckedContinuation<NSImage, Error>) in
      webView.takeSnapshot(with: snapConfig) { image, error in
        if let error { cont.resume(throwing: error) }
        else if let image { cont.resume(returning: image) }
        else { cont.resume(throwing: NSError(domain: "VellumTest", code: 2)) }
      }
    }),
      let tiff = img.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:])
    {
      try? png.write(to: URL(fileURLWithPath: "/tmp/vellum-uml-snapshot.png"))
    }

    // Toggle theme to dark and verify both UML SVGs re-render cleanly (not stuck loading).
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
    XCTAssertTrue(darkReady, "Expected dark-mode toggle to re-render both embedded UML SVGs")

    // Open standalone PlantUML file and confirm auto-hydration into #vellum-stage-inner.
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
