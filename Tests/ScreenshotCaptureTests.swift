import AppKit
import SwiftUI
import WebKit
import XCTest
@testable import Vellum

@MainActor
final class ScreenshotCaptureTests: XCTestCase {
  private final class NavDelegate: NSObject, WKNavigationDelegate {
    var onFinish: (() -> Void)?
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      onFinish?()
    }
  }

  private struct WindowStyle {
    let title: String
    let badge: String
    let isDark: Bool
    let isPaper: Bool
    let canvasMargin: CGFloat = 36
    let cornerRadius: CGFloat = 12
    let titlebarHeight: CGFloat = 38

    var studioBg: NSColor {
      if isDark {
        return NSColor(calibratedRed: 0.06, green: 0.065, blue: 0.08, alpha: 1)
      }
      if isPaper {
        return NSColor(calibratedRed: 0.90, green: 0.87, blue: 0.81, alpha: 1)
      }
      return NSColor(calibratedRed: 0.91, green: 0.92, blue: 0.94, alpha: 1)
    }

    var titlebarBg: NSColor {
      if isDark {
        return NSColor(calibratedRed: 0.11, green: 0.11, blue: 0.125, alpha: 1)
      }
      if isPaper {
        return NSColor(calibratedRed: 0.955, green: 0.935, blue: 0.89, alpha: 1)
      }
      return NSColor(calibratedRed: 0.965, green: 0.965, blue: 0.972, alpha: 1)
    }

    var titleInk: NSColor {
      if isDark {
        return NSColor(calibratedWhite: 0.90, alpha: 1)
      }
      return NSColor(calibratedWhite: 0.18, alpha: 1)
    }

    var borderColor: NSColor {
      if isDark {
        return NSColor(calibratedWhite: 1.0, alpha: 0.14)
      }
      return NSColor(calibratedWhite: 0.0, alpha: 0.12)
    }

    var badgeBg: NSColor {
      if isDark {
        return NSColor(calibratedWhite: 1.0, alpha: 0.10)
      }
      return NSColor(calibratedWhite: 0.0, alpha: 0.07)
    }

    var badgeInk: NSColor {
      if isDark {
        return NSColor(calibratedWhite: 0.78, alpha: 1)
      }
      return NSColor(calibratedWhite: 0.36, alpha: 1)
    }

    var dividerColor: NSColor {
      if isDark {
        return NSColor(calibratedWhite: 1.0, alpha: 0.08)
      }
      return NSColor(calibratedWhite: 0.0, alpha: 0.09)
    }
  }

  private var screenshotsDir: URL {
    let repoRoot = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    return repoRoot.appendingPathComponent("docs/screenshots", isDirectory: true)
  }

  private var samplesDir: URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("Samples", isDirectory: true)
  }

  private func sampleURL(_ filename: String) -> URL {
    samplesDir.appendingPathComponent(filename)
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

  private func makeHostWindow(size: NSSize, contentView: NSView, isDark: Bool) -> NSWindow {
    let window = NSWindow(
      contentRect: NSRect(origin: NSPoint(x: -2000, y: 200), size: size),
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    window.contentView = contentView
    window.orderFrontRegardless()
    return window
  }

  private func makeWebView(size: NSSize) -> (WKWebView, VellumSchemeHandler, NavDelegate, NSWindow) {
    let handler = VellumSchemeHandler()
    let config = WKWebViewConfiguration()
    config.setURLSchemeHandler(handler, forURLScheme: VellumSchemeHandler.scheme)
    handler.renderedHTMLProvider = {
      guard let url = Bundle.main.url(forResource: "reader", withExtension: "html", subdirectory: "Web") else {
        return nil
      }
      return try? Data(contentsOf: url)
    }

    let webView = WKWebView(frame: NSRect(origin: .zero, size: size), configuration: config)
    webView.setValue(false, forKey: "drawsBackground")
    let delegate = NavDelegate()
    webView.navigationDelegate = delegate
    let window = makeHostWindow(size: size, contentView: webView, isDark: false)
    return (webView, handler, delegate, window)
  }

  private func loadReader(webView: WKWebView, delegate: NavDelegate, token: String) async {
    let exp = expectation(description: "load-\(token)")
    delegate.onFinish = {
      delegate.onFinish = nil
      exp.fulfill()
    }
    let url = URL(string: "\(VellumSchemeHandler.scheme)://\(VellumSchemeHandler.host)\(VellumSchemeHandler.renderPath)?cap=\(token)")!
    webView.load(URLRequest(url: url))
    await fulfillment(of: [exp], timeout: 12.0)
  }

  private func waitForCondition(webView: WKWebView, js: String, timeout: TimeInterval = 18.0) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      if let flag = try? await webView.evaluateJavaScript(js) as? Bool, flag {
        return true
      }
      try? await Task.sleep(nanoseconds: 100_000_000)
    }
    return false
  }

  private func settleWebView(_ webView: WKWebView, ms: UInt64 = 350) async {
    _ = try? await webView.callAsyncJavaScript(
      "if (document.fonts && document.fonts.ready) { await document.fonts.ready; } return true;",
      arguments: [:],
      in: nil,
      contentWorld: .page
    )
    try? await Task.sleep(nanoseconds: ms * 1_000_000)
  }

  private func snapshotWebView(_ webView: WKWebView, logicalSize: NSSize) async throws -> NSImage {
    let config = WKSnapshotConfiguration()
    config.rect = NSRect(origin: .zero, size: logicalSize)
    config.snapshotWidth = NSNumber(value: Int(logicalSize.width * 2))
    return try await withCheckedThrowingContinuation { cont in
      webView.takeSnapshot(with: config) { image, error in
        if let error {
          cont.resume(throwing: error)
        } else if let image {
          cont.resume(returning: image)
        } else {
          cont.resume(throwing: NSError(domain: "VellumCapture", code: 1, userInfo: [NSLocalizedDescriptionKey: "Nil snapshot"]))
        }
      }
    }
  }

  private func renderSwiftUIView<V: View>(_ view: V, size: NSSize, isDark: Bool) async throws -> NSImage {
    let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
    hosting.frame = NSRect(origin: .zero, size: size)
    hosting.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    let window = makeHostWindow(size: size, contentView: hosting, isDark: isDark)
    defer { window.close() }

    hosting.layoutSubtreeIfNeeded()
    try? await Task.sleep(nanoseconds: 1_200_000_000)
    hosting.layoutSubtreeIfNeeded()

    let scale: CGFloat = 2
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: Int(size.width * scale),
      pixelsHigh: Int(size.height * scale),
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    ) else {
      throw NSError(domain: "VellumCapture", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate bitmap"])
    }
    rep.size = size
    hosting.cacheDisplay(in: hosting.bounds, to: rep)

    let image = NSImage(size: size)
    image.addRepresentation(rep)
    return image
  }

  private func compositeWindow(
    contentImage: NSImage,
    contentSize: NSSize,
    sidebarImage: NSImage? = nil,
    sidebarWidth: CGFloat = 0,
    style: WindowStyle
  ) throws -> Data {
    let scale: CGFloat = 2
    let winW = sidebarWidth + contentSize.width
    let winH = style.titlebarHeight + contentSize.height
    let totalW = winW + style.canvasMargin * 2
    let totalH = winH + style.canvasMargin * 2

    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: Int(totalW * scale),
      pixelsHigh: Int(totalH * scale),
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    ) else {
      throw NSError(domain: "VellumCapture", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate composite bitmap"])
    }
    rep.size = NSSize(width: totalW, height: totalH)

    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
      throw NSError(domain: "VellumCapture", code: 4, userInfo: [NSLocalizedDescriptionKey: "Failed to create graphics context"])
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    defer { NSGraphicsContext.restoreGraphicsState() }

    // Studio background with subtle radial sheen
    let fullRect = NSRect(origin: .zero, size: NSSize(width: totalW, height: totalH))
    style.studioBg.setFill()
    fullRect.fill()

    let winRect = NSRect(x: style.canvasMargin, y: style.canvasMargin, width: winW, height: winH)
    let winPath = NSBezierPath(roundedRect: winRect, xRadius: style.cornerRadius, yRadius: style.cornerRadius)

    // Soft macOS drop shadow
    ctx.cgContext.saveGState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(style.isDark ? 0.58 : 0.22)
    shadow.shadowBlurRadius = 28
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.set()
    style.titlebarBg.setFill()
    winPath.fill()
    ctx.cgContext.restoreGState()

    // Clip to rounded window
    ctx.cgContext.saveGState()
    winPath.addClip()

    // Fill body content
    let contentRect = NSRect(x: winRect.minX + sidebarWidth, y: winRect.minY, width: contentSize.width, height: contentSize.height)
    contentImage.draw(in: contentRect, from: .zero, operation: .sourceOver, fraction: 1.0)

    if let sidebarImage, sidebarWidth > 0 {
      let sideRect = NSRect(x: winRect.minX, y: winRect.minY, width: sidebarWidth, height: contentSize.height)
      sidebarImage.draw(in: sideRect, from: .zero, operation: .sourceOver, fraction: 1.0)
      style.dividerColor.setFill()
      NSRect(x: sideRect.maxX - 1, y: sideRect.minY, width: 1, height: sideRect.height).fill()
    }

    // Titlebar
    let tbRect = NSRect(x: winRect.minX, y: winRect.maxY - style.titlebarHeight, width: winW, height: style.titlebarHeight)
    style.titlebarBg.setFill()
    tbRect.fill()

    // Titlebar bottom divider
    style.dividerColor.setFill()
    NSRect(x: tbRect.minX, y: tbRect.minY, width: tbRect.width, height: 1).fill()

    // Traffic lights
    let dotY = tbRect.midY - 6
    let colors: [NSColor] = [
      NSColor(calibratedRed: 1.0, green: 0.373, blue: 0.341, alpha: 1),
      NSColor(calibratedRed: 0.996, green: 0.737, blue: 0.180, alpha: 1),
      NSColor(calibratedRed: 0.157, green: 0.784, blue: 0.251, alpha: 1),
    ]
    for (idx, color) in colors.enumerated() {
      let dotRect = NSRect(x: tbRect.minX + 16 + CGFloat(idx) * 20, y: dotY, width: 12, height: 12)
      color.setFill()
      NSBezierPath(ovalIn: dotRect).fill()
    }

    // Title & badge pill
    let titleAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
      .foregroundColor: style.titleInk,
    ]
    let titleStr = style.title as NSString
    let titleSize = titleStr.size(withAttributes: titleAttrs)
    let badgeAttrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .semibold),
      .foregroundColor: style.badgeInk,
    ]
    let badgeStr = style.badge as NSString
    let badgeTextSize = badgeStr.size(withAttributes: badgeAttrs)
    let badgeW = badgeTextSize.width + 14
    let badgeH: CGFloat = 19
    let groupW = badgeW + 8 + titleSize.width
    let groupX = tbRect.midX - groupW / 2

    let badgeRect = NSRect(x: groupX, y: tbRect.midY - badgeH / 2, width: badgeW, height: badgeH)
    style.badgeBg.setFill()
    NSBezierPath(roundedRect: badgeRect, xRadius: badgeH / 2, yRadius: badgeH / 2).fill()
    badgeStr.draw(at: NSPoint(x: badgeRect.minX + 7, y: badgeRect.midY - badgeTextSize.height / 2 - 0.5), withAttributes: badgeAttrs)
    titleStr.draw(at: NSPoint(x: badgeRect.maxX + 8, y: tbRect.midY - titleSize.height / 2 - 0.5), withAttributes: titleAttrs)

    ctx.cgContext.restoreGState()

    // Crisp outer window border
    style.borderColor.setStroke()
    winPath.lineWidth = 1
    winPath.stroke()

    guard let png = rep.representation(using: .png, properties: [:]) else {
      throw NSError(domain: "VellumCapture", code: 5, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    return png
  }

  private func savePNG(_ data: Data, filename: String) throws {
    try FileManager.default.createDirectory(at: screenshotsDir, withIntermediateDirectories: true)
    let outURL = screenshotsDir.appendingPathComponent(filename)
    try data.write(to: outURL, options: .atomic)
    print("📸 Saved \(outURL.lastPathComponent) (\(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)))")
  }

  private func hydrateShowcase(
    webView: WKWebView,
    handler: VellumSchemeHandler,
    delegate: NavDelegate,
    theme: String,
    token: String
  ) async throws {
    let url = sampleURL("showcase.md")
    let raw = try String(contentsOf: url, encoding: .utf8)
    let pre = MarkdownPreprocessor.preprocess(raw)
    handler.documentDirectory = samplesDir
    await loadReader(webView: webView, delegate: delegate, token: token)

    let payload: [String: Any] = [
      "mode": "markdown",
      "theme": theme,
      "markdown": pre.markdownBody,
      "frontmatter": pre.frontmatter.map { ["key": $0.key, "value": $0.value] },
      "preserveScroll": false,
    ]
    _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(payload))); true;")

    let isDark = theme == "dark"
    let umlResults = await PlantUMLRenderer.shared.renderBatch(pre.umlBlocks, isDarkMode: isDark)
    for (id, res) in umlResults {
      let resJSON = try jsonLiteral(["svg": res.svg ?? "", "source": res.source, "errorMessage": res.errorMessage ?? ""])
      _ = try await webView.evaluateJavaScript("window.VellumReader.setEmbeddedUML(\(try jsonLiteral(id)), \(resJSON)); true;")
    }

    if RuntimeLocator.findGraphvizDot() != nil {
      let dotResults = await GraphvizRenderer.shared.renderBatch(pre.dotBlocks, isDarkMode: isDark)
      for (id, res) in dotResults {
        let resJSON = try jsonLiteral(["svg": res.svg ?? "", "source": res.source, "errorMessage": res.errorMessage ?? ""])
        _ = try await webView.evaluateJavaScript("window.VellumReader.setEmbeddedDOT(\(try jsonLiteral(id)), \(resJSON)); true;")
      }
    }

    let ok = await waitForCondition(
      webView: webView,
      js: """
      Boolean(
        document.querySelector('.katex') &&
        document.querySelector('.vellum-diagram-card[data-diagram-kind="mermaid"] svg') &&
        document.querySelectorAll('.vellum-diagram-card[data-diagram-kind="uml"] svg').length === 2 &&
        document.querySelectorAll('.vellum-diagram-loading').length === 0
      )
      """
    )
    XCTAssertTrue(ok, "Showcase failed to finish rendering for \(token)")
    await settleWebView(webView, ms: 400)
  }

  func testCaptureAllFeatureScreenshots() async throws {
    guard ProcessInfo.processInfo.environment["VELLUM_CAPTURE_SCREENSHOTS"] == "1" else {
      throw XCTSkip("Set VELLUM_CAPTURE_SCREENSHOTS=1 to capture feature screenshots.")
    }

    // 1. showcase-light.png (with OutlineSidebar)
    do {
      let contentSize = NSSize(width: 980, height: 830)
      let sidebarW: CGFloat = 220
      let (webView, handler, delegate, window) = makeWebView(size: contentSize)
      defer { window.close() }
      try await hydrateShowcase(webView: webView, handler: handler, delegate: delegate, theme: "light", token: "cap-light")
      _ = try await webView.evaluateJavaScript("window.scrollTo(0, 0); true;")
      await settleWebView(webView, ms: 250)
      let webImg = try await snapshotWebView(webView, logicalSize: contentSize)

      let toc = [
        TOCItem(id: "vellum-rendering-showcase", level: 1, title: "Vellum Rendering Showcase"),
        TOCItem(id: "typography--tables", level: 2, title: "Typography & Tables"),
        TOCItem(id: "launch-checklist", level: 3, title: "Launch Checklist"),
        TOCItem(id: "syntax-highlighting", level: 2, title: "Syntax Highlighting"),
        TOCItem(id: "embedded-mermaid-graph", level: 2, title: "Embedded Mermaid Graph"),
        TOCItem(id: "embedded-uml-sequence-diagram", level: 2, title: "Embedded UML Sequence"),
        TOCItem(id: "embedded-uml-class-diagram", level: 2, title: "Embedded UML Class"),
        TOCItem(id: "math--active-recall", level: 2, title: "Math & Active Recall"),
        TOCItem(id: "embedded-graphviz-dot", level: 2, title: "Embedded Graphviz DOT"),
      ]
      let sideImg = try await renderSwiftUIView(
        OutlineSidebar(items: toc, onSelect: { _ in }),
        size: NSSize(width: sidebarW, height: contentSize.height),
        isDark: false
      )
      let png = try compositeWindow(
        contentImage: webImg,
        contentSize: contentSize,
        sidebarImage: sideImg,
        sidebarWidth: sidebarW,
        style: WindowStyle(title: "showcase.md", badge: "MD", isDark: false, isPaper: false)
      )
      try savePNG(png, filename: "showcase-light.png")
    }

    // 2. diagrams-dark.png (Mermaid + UML sequence in dark mode)
    do {
      let contentSize = NSSize(width: 1120, height: 860)
      let (webView, handler, delegate, window) = makeWebView(size: contentSize)
      defer { window.close() }
      try await hydrateShowcase(webView: webView, handler: handler, delegate: delegate, theme: "dark", token: "cap-dark")
      _ = try await webView.evaluateJavaScript("""
        (function () {
          const el = document.getElementById('embedded-mermaid-graph');
          if (el) window.scrollTo(0, Math.max(0, el.offsetTop - 22));
          return true;
        })()
      """)
      await settleWebView(webView, ms: 300)
      let img = try await snapshotWebView(webView, logicalSize: contentSize)
      let png = try compositeWindow(
        contentImage: img,
        contentSize: contentSize,
        style: WindowStyle(title: "showcase.md", badge: "MD", isDark: true, isPaper: false)
      )
      try savePNG(png, filename: "diagrams-dark.png")
    }

    // 3. standalone-uml.png (full dot-grid canvas + HUD)
    do {
      let contentSize = NSSize(width: 1120, height: 680)
      let (webView, handler, delegate, window) = makeWebView(size: contentSize)
      defer { window.close() }
      let url = sampleURL("sequence-and-class.puml")
      let source = try String(contentsOf: url, encoding: .utf8)
      handler.documentDirectory = samplesDir
      await loadReader(webView: webView, delegate: delegate, token: "cap-uml")
      _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "uml", "theme": "dark", "diagramSource": source]))); true;")
      let res = await PlantUMLRenderer.shared.render(source: source, isDarkMode: true)
      XCTAssertNotNil(res.svg)
      let resJSON = try jsonLiteral(["svg": res.svg ?? "", "source": res.source])
      _ = try await webView.evaluateJavaScript("window.VellumReader.setStandaloneUML(\(resJSON)); true;")
      let ok = await waitForCondition(webView: webView, js: "Boolean(document.querySelector('#vellum-stage-inner svg'))")
      XCTAssertTrue(ok)
      _ = try await webView.evaluateJavaScript("window.VellumReader.fitStage(); true;")
      await settleWebView(webView, ms: 350)
      _ = try await webView.evaluateJavaScript("window.VellumReader.fitStage(); true;")
      try? await Task.sleep(nanoseconds: 120_000_000)
      let img = try await snapshotWebView(webView, logicalSize: contentSize)
      let png = try compositeWindow(
        contentImage: img,
        contentSize: contentSize,
        style: WindowStyle(title: "sequence-and-class.puml", badge: "UML", isDark: true, isPaper: false)
      )
      try savePNG(png, filename: "standalone-uml.png")
    }

    // 4. study-paper.png (Paper theme + Study Mode + KaTeX + Cloze + DOT)
    do {
      let contentSize = NSSize(width: 1120, height: 760)
      let (webView, handler, delegate, window) = makeWebView(size: contentSize)
      defer { window.close() }
      try await hydrateShowcase(webView: webView, handler: handler, delegate: delegate, theme: "paper", token: "cap-paper")
      _ = try await webView.evaluateJavaScript("window.VellumReader.setStudyMode(true); true;")
      _ = await waitForCondition(webView: webView, js: "document.querySelectorAll('.vellum-cloze').length >= 1")
      await settleWebView(webView, ms: 250)
      _ = try await webView.evaluateJavaScript("""
        (function () {
          const el = document.getElementById('math-active-recall');
          if (el) window.scrollTo(0, Math.max(0, el.offsetTop - 58));
          return true;
        })()
      """)
      await settleWebView(webView, ms: 300)
      let img = try await snapshotWebView(webView, logicalSize: contentSize)
      let png = try compositeWindow(
        contentImage: img,
        contentSize: contentSize,
        style: WindowStyle(title: "showcase.md — Study Mode", badge: "MD", isDark: false, isPaper: true)
      )
      try savePNG(png, filename: "study-paper.png")
    }

    // 5. contact-sheet.png (real SwiftUI ContactSheetView)
    do {
      let contentSize = NSSize(width: 1120, height: 680)
      let img = try await renderSwiftUIView(
        ContactSheetView(
          directory: samplesDir,
          onOpenFile: { _ in },
          onBatchExport: { _ in },
          onClose: {}
        ),
        size: contentSize,
        isDark: false
      )
      let png = try compositeWindow(
        contentImage: img,
        contentSize: contentSize,
        style: WindowStyle(title: "Samples", badge: "GRID", isDark: false, isPaper: false)
      )
      try savePNG(png, filename: "contact-sheet.png")
    }

    // 6. ai-eval-jsonl.png (eval-trace.jsonl, Dark mode with Thinking & Tool Calls expanded)
    do {
      let contentSize = NSSize(width: 1080, height: 850)
      let (webView, handler, delegate, window) = makeWebView(size: contentSize)
      defer { window.close() }
      let raw = try String(contentsOf: sampleURL("eval-trace.jsonl"), encoding: .utf8)
      handler.documentDirectory = samplesDir
      await loadReader(webView: webView, delegate: delegate, token: "cap-jsonl")
      _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "jsonl", "theme": "dark", "rawText": raw]))); true;")
      let ok = await waitForCondition(webView: webView, js: "document.querySelectorAll('.vellum-jsonl-turn').length >= 3")
      XCTAssertTrue(ok)
      _ = try await webView.evaluateJavaScript("document.querySelectorAll('details').forEach(d => d.open = true); true;")
      await settleWebView(webView, ms: 300)
      let img = try await snapshotWebView(webView, logicalSize: contentSize)
      let png = try compositeWindow(
        contentImage: img,
        contentSize: contentSize,
        style: WindowStyle(title: "eval-trace.jsonl", badge: "JSONL", isDark: true, isPaper: false)
      )
      try savePNG(png, filename: "ai-eval-jsonl.png")
    }

    // 7. notebook-ipynb.png (notebook.ipynb, Light mode)
    do {
      let contentSize = NSSize(width: 1020, height: 600)
      let (webView, handler, delegate, window) = makeWebView(size: contentSize)
      defer { window.close() }
      let raw = try String(contentsOf: sampleURL("notebook.ipynb"), encoding: .utf8)
      handler.documentDirectory = samplesDir
      await loadReader(webView: webView, delegate: delegate, token: "cap-ipynb")
      _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "ipynb", "theme": "light", "rawText": raw]))); true;")
      let ok = await waitForCondition(webView: webView, js: "Boolean(document.querySelector('.vellum-ipynb-cell') && document.querySelector('.katex'))")
      XCTAssertTrue(ok)
      await settleWebView(webView, ms: 350)
      let img = try await snapshotWebView(webView, logicalSize: contentSize)
      let png = try compositeWindow(
        contentImage: img,
        contentSize: contentSize,
        style: WindowStyle(title: "notebook.ipynb", badge: "IPYNB", isDark: false, isPaper: false)
      )
      try savePNG(png, filename: "notebook-ipynb.png")
    }

    // 8. csv-table.png (metrics.csv, Light mode)
    do {
      let contentSize = NSSize(width: 1020, height: 520)
      let (webView, handler, delegate, window) = makeWebView(size: contentSize)
      defer { window.close() }
      let raw = try String(contentsOf: sampleURL("metrics.csv"), encoding: .utf8)
      handler.documentDirectory = samplesDir
      await loadReader(webView: webView, delegate: delegate, token: "cap-csv")
      _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "csv", "theme": "light", "rawText": raw]))); true;")
      let ok = await waitForCondition(webView: webView, js: "document.querySelectorAll('.vellum-csv-table tbody tr').length === 4")
      XCTAssertTrue(ok)
      await settleWebView(webView, ms: 250)
      let img = try await snapshotWebView(webView, logicalSize: contentSize)
      let png = try compositeWindow(
        contentImage: img,
        contentSize: contentSize,
        style: WindowStyle(title: "metrics.csv", badge: "CSV", isDark: false, isPaper: false)
      )
      try savePNG(png, filename: "csv-table.png")
    }

    // 9. unified-diff.png (changes.diff, Dark mode)
    do {
      let contentSize = NSSize(width: 1020, height: 520)
      let (webView, handler, delegate, window) = makeWebView(size: contentSize)
      defer { window.close() }
      let raw = try String(contentsOf: sampleURL("changes.diff"), encoding: .utf8)
      handler.documentDirectory = samplesDir
      await loadReader(webView: webView, delegate: delegate, token: "cap-diff")
      _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "diff", "theme": "dark", "rawText": raw]))); true;")
      let ok = await waitForCondition(webView: webView, js: "Boolean(document.querySelector('.vellum-diff-add'))")
      XCTAssertTrue(ok)
      await settleWebView(webView, ms: 250)
      let img = try await snapshotWebView(webView, logicalSize: contentSize)
      let png = try compositeWindow(
        contentImage: img,
        contentSize: contentSize,
        style: WindowStyle(title: "changes.diff", badge: "DIFF", isDark: true, isPaper: false)
      )
      try savePNG(png, filename: "unified-diff.png")
    }

    // 10. vegalite-chart.png (chart.vl.json, Light mode on canvas)
    do {
      let contentSize = NSSize(width: 1060, height: 620)
      let (webView, handler, delegate, window) = makeWebView(size: contentSize)
      defer { window.close() }
      let raw = try String(contentsOf: sampleURL("chart.vl.json"), encoding: .utf8)
      handler.documentDirectory = samplesDir
      await loadReader(webView: webView, delegate: delegate, token: "cap-vega")
      _ = try await webView.evaluateJavaScript("window.VellumReader.renderPayload(\(try jsonLiteral(["mode": "vegalite", "theme": "light", "diagramSource": raw]))); true;")
      let ok = await waitForCondition(webView: webView, js: "Boolean(document.querySelector('#vellum-stage-inner svg'))", timeout: 15.0)
      XCTAssertTrue(ok)
      _ = try await webView.evaluateJavaScript("window.VellumReader.fitStage(); true;")
      await settleWebView(webView, ms: 350)
      _ = try await webView.evaluateJavaScript("window.VellumReader.fitStage(); true;")
      try? await Task.sleep(nanoseconds: 120_000_000)
      let img = try await snapshotWebView(webView, logicalSize: contentSize)
      let png = try compositeWindow(
        contentImage: img,
        contentSize: contentSize,
        style: WindowStyle(title: "chart.vl.json", badge: "Vega", isDark: false, isPaper: false)
      )
      try savePNG(png, filename: "vegalite-chart.png")
    }
  }
}
