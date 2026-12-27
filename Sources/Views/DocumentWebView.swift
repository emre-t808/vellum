import AppKit
import SwiftUI
import WebKit

struct DocumentWebView: NSViewRepresentable {
  let document: DocumentModel
  let renderRevision: Int
  let umlUpdateRevision: Int
  let zoomScale: Double
  let pendingScrollHeadingID: String?
  let findRequest: DocumentModel.FindRequest?
  let exportPDFTrigger: Int
  let printTrigger: Int
  let fitStageTrigger: Int
  let isDarkMode: Bool
  let onNavigateLocalFile: (URL) -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(parent: self)
  }

  func makeNSView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    let controller = WKUserContentController()
    controller.add(context.coordinator, name: "vellum")
    config.userContentController = controller
    config.setURLSchemeHandler(context.coordinator.schemeHandler, forURLScheme: VellumSchemeHandler.scheme)
    config.preferences.setValue(true, forKey: "developerExtrasEnabled")

    let webView = WKWebView(frame: .zero, configuration: config)
    webView.navigationDelegate = context.coordinator
    webView.setValue(false, forKey: "drawsBackground")
    context.coordinator.webView = webView
    context.coordinator.schemeHandler.renderedHTMLProvider = {
      Self.loadReaderShellData()
    }
    return webView
  }

  func updateNSView(_ webView: WKWebView, context: Context) {
    let coordinator = context.coordinator
    coordinator.parent = self

    if abs(webView.pageZoom - zoomScale) > 0.001 {
      webView.pageZoom = zoomScale
    }

    if let fileURL = document.fileURL, let kind = document.kind {
      coordinator.schemeHandler.documentDirectory = fileURL.deletingLastPathComponent()

      if coordinator.loadedRevision != renderRevision {
        coordinator.loadedRevision = renderRevision
        coordinator.loadedKind = kind
        coordinator.lastTheme = isDarkMode
        coordinator.pushedUMLRevision = -1
        coordinator.isPageReady = false
        coordinator.loadDocument(webView: webView, url: fileURL, kind: kind)
      } else if coordinator.lastTheme != isDarkMode {
        coordinator.lastTheme = isDarkMode
        coordinator.applyThemeChange(webView: webView, kind: kind, isDarkMode: isDarkMode)
      }

      if coordinator.isPageReady && coordinator.pushedUMLRevision != umlUpdateRevision {
        coordinator.pushUMLResults(webView: webView)
      }
    }

    if let headingID = pendingScrollHeadingID {
      Task { @MainActor in
        document.pendingScrollHeadingID = nil
        coordinator.scrollToHeading(webView: webView, id: headingID)
      }
    }

    if let request = findRequest, coordinator.lastFindRequestID != request.id {
      coordinator.lastFindRequestID = request.id
      coordinator.runFind(webView: webView, request: request)
    }

    if coordinator.lastExportTrigger != exportPDFTrigger {
      coordinator.lastExportTrigger = exportPDFTrigger
      coordinator.exportPDF(webView: webView)
    }

    if coordinator.lastPrintTrigger != printTrigger {
      coordinator.lastPrintTrigger = printTrigger
      coordinator.printDocument(webView: webView)
    }

    if coordinator.lastFitTrigger != fitStageTrigger {
      coordinator.lastFitTrigger = fitStageTrigger
      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.fitStage();")
    }
  }

  private static func loadReaderShellData() -> Data? {
    guard let url = Bundle.main.url(forResource: "reader", withExtension: "html", subdirectory: "Web") else {
      return nil
    }
    return try? Data(contentsOf: url)
  }

  @MainActor
  final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    var parent: DocumentWebView
    let schemeHandler = VellumSchemeHandler()
    weak var webView: WKWebView?

    var loadedRevision: Int = -1
    var loadedKind: DocumentKind?
    var lastTheme: Bool = false
    var isPageReady: Bool = false
    var pushedUMLRevision: Int = -1
    var lastFindRequestID: Int = -1
    var lastExportTrigger: Int = 0
    var lastPrintTrigger: Int = 0
    var lastFitTrigger: Int = 0

    init(parent: DocumentWebView) {
      self.parent = parent
    }

    func loadDocument(webView: WKWebView, url: URL, kind: DocumentKind) {
      if kind == .html {
        let dir = url.deletingLastPathComponent()
        webView.loadFileURL(url, allowingReadAccessTo: dir)
      } else {
        let renderURL = URL(string: "\(VellumSchemeHandler.scheme)://\(VellumSchemeHandler.host)\(VellumSchemeHandler.renderPath)?v=\(loadedRevision)")!
        webView.load(URLRequest(url: renderURL))
      }
    }

    func applyThemeChange(webView: WKWebView, kind: DocumentKind, isDarkMode: Bool) {
      guard kind != .html else { return }
      let themeName = isDarkMode ? "dark" : "light"
      isPageReady = false
      pushedUMLRevision = -1
      parent.document.updateEffectiveAppearance(isDark: isDarkMode)
      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.setTheme('\(themeName)');") { [weak self] _, _ in
        Task { @MainActor in
          guard let self else { return }
          self.isPageReady = true
          if self.pushedUMLRevision != self.parent.document.umlUpdateRevision {
            self.pushUMLResults(webView: webView)
          }
        }
      }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      guard let kind = loadedKind else { return }
      if kind == .html {
        isPageReady = true
        injectMermaidIfNeeded(webView: webView)
        return
      }
      pushPayload(webView: webView, kind: kind)
    }

    func pushPayload(webView: WKWebView, kind: DocumentKind) {
      let doc = parent.document
      let theme = parent.isDarkMode ? "dark" : "light"
      var payload: [String: Any] = [
        "mode": kind.rawValue,
        "theme": theme,
        "preserveScroll": doc.preserveScrollOnNextRender,
      ]

      switch kind {
      case .markdown:
        let pre = doc.preprocessed ?? MarkdownPreprocessor.preprocess(doc.rawText)
        payload["markdown"] = pre.markdownBody
        payload["frontmatter"] = pre.frontmatter.map { ["key": $0.key, "value": $0.value] }
      case .mermaid:
        payload["diagramSource"] = doc.rawText
      case .uml:
        payload["diagramSource"] = doc.rawText
      case .html:
        return
      }

      guard let jsonData = try? JSONSerialization.data(withJSONObject: payload),
        let jsonString = String(data: jsonData, encoding: .utf8)
      else {
        return
      }

      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.renderPayload(\(jsonString));") { [weak self] _, _ in
        Task { @MainActor in
          guard let self else { return }
          self.isPageReady = true
          self.pushUMLResults(webView: webView)
        }
      }
    }

    func pushUMLResults(webView: WKWebView) {
      let doc = parent.document
      guard let kind = doc.kind else { return }

      if kind == .uml, let result = doc.standaloneUMLResult {
        pushedUMLRevision = doc.umlUpdateRevision
        var obj: [String: Any] = ["source": result.source]
        if let svg = result.svg { obj["svg"] = svg }
        if let err = result.errorMessage { obj["errorMessage"] = err }
        if let json = Self.jsonLiteral(obj) {
          webView.evaluateJavaScript("window.VellumReader && window.VellumReader.setStandaloneUML(\(json));")
        }
        return
      }

      if kind == .markdown, !doc.umlResults.isEmpty {
        pushedUMLRevision = doc.umlUpdateRevision
        for (blockID, result) in doc.umlResults {
          var obj: [String: Any] = ["source": result.source]
          if let svg = result.svg { obj["svg"] = svg }
          if let err = result.errorMessage { obj["errorMessage"] = err }
          if let idJSON = Self.jsonLiteral(blockID), let resJSON = Self.jsonLiteral(obj) {
            webView.evaluateJavaScript("window.VellumReader && window.VellumReader.setEmbeddedUML(\(idJSON), \(resJSON));")
          }
        }
      }
    }

    private func injectMermaidIfNeeded(webView: WKWebView) {
      let checkJS = "Boolean(document.querySelector('.mermaid') && !window.mermaid)"
      webView.evaluateJavaScript(checkJS) { value, _ in
        guard let needsMermaid = value as? Bool, needsMermaid else { return }
        guard let mermaidURL = Bundle.main.url(
          forResource: "mermaid.min",
          withExtension: "js",
          subdirectory: "Web/vendor"
        ),
          let scriptSource = try? String(contentsOf: mermaidURL, encoding: .utf8)
        else {
          return
        }
        let initTheme = self.parent.isDarkMode ? "dark" : "neutral"
        let runJS = """
        \(scriptSource)
        if (window.mermaid) {
          window.mermaid.initialize({ startOnLoad: false, theme: '\(initTheme)', securityLevel: 'loose' });
          window.mermaid.run({ querySelector: '.mermaid' }).catch(function(){});
        }
        """
        Task { @MainActor in
          webView.evaluateJavaScript(runJS)
        }
      }
    }

    func webView(
      _ webView: WKWebView,
      decidePolicyFor navigationAction: WKNavigationAction,
      decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
      guard let targetURL = navigationAction.request.url else {
        decisionHandler(.allow)
        return
      }

      if navigationAction.navigationType == .linkActivated {
        let scheme = (targetURL.scheme ?? "").lowercased()
        if scheme == "http" || scheme == "https" || scheme == "mailto" {
          NSWorkspace.shared.open(targetURL)
          decisionHandler(.cancel)
          return
        }

        if scheme == VellumSchemeHandler.scheme {
          if targetURL.path == VellumSchemeHandler.renderPath, targetURL.fragment != nil {
            decisionHandler(.allow)
            return
          }
          if targetURL.path.hasPrefix("/__doc__/"),
            let docDir = schemeHandler.documentDirectory
          {
            let relative = String(targetURL.path.dropFirst("/__doc__/".count))
            let decoded = relative.removingPercentEncoding ?? relative
            let localURL = URL(fileURLWithPath: decoded, relativeTo: docDir).standardizedFileURL
            if DocumentKind.isSupported(url: localURL), FileManager.default.fileExists(atPath: localURL.path) {
              parent.onNavigateLocalFile(localURL)
              decisionHandler(.cancel)
              return
            }
          }
        }

        if targetURL.isFileURL {
          if targetURL.standardizedFileURL == parent.document.fileURL?.standardizedFileURL,
            targetURL.fragment != nil
          {
            decisionHandler(.allow)
            return
          }
          if DocumentKind.isSupported(url: targetURL), FileManager.default.fileExists(atPath: targetURL.path) {
            parent.onNavigateLocalFile(targetURL)
            decisionHandler(.cancel)
            return
          }
        }
      }

      decisionHandler(.allow)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
      guard let dict = message.body as? [String: Any],
        let type = dict["type"] as? String
      else {
        return
      }

      switch type {
      case "toc":
        guard let rawItems = dict["items"] as? [[String: Any]] else { return }
        let items = rawItems.compactMap { entry -> TOCItem? in
          guard let id = entry["id"] as? String,
            let level = entry["level"] as? Int,
            let title = entry["title"] as? String
          else {
            return nil
          }
          return TOCItem(id: id, level: level, title: title)
        }
        parent.document.tocItems = items
      case "copy":
        if let text = dict["text"] as? String {
          let pasteboard = NSPasteboard.general
          pasteboard.clearContents()
          pasteboard.setString(text, forType: .string)
        }
      default:
        break
      }
    }

    func scrollToHeading(webView: WKWebView, id: String) {
      guard let literal = Self.jsonLiteral(id) else { return }
      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.scrollToHeading(\(literal));")
    }

    func runFind(webView: WKWebView, request: DocumentModel.FindRequest) {
      if request.clear {
        webView.evaluateJavaScript("window.VellumReader ? window.VellumReader.clearFind() : window.getSelection()?.removeAllRanges();")
        return
      }
      guard let literal = Self.jsonLiteral(request.query) else { return }
      let backwards = request.backwards ? "true" : "false"
      webView.evaluateJavaScript("window.find(\(literal), false, \(backwards), true, false, false, false);")
    }

    func exportPDF(webView: WKWebView) {
      guard let sourceURL = parent.document.fileURL else { return }
      let panel = NSSavePanel()
      panel.allowedContentTypes = [.pdf]
      panel.nameFieldStringValue = sourceURL.deletingPathExtension().lastPathComponent + ".pdf"
      guard panel.runModal() == .OK, let destURL = panel.url else { return }

      let config = WKPDFConfiguration()
      webView.createPDF(configuration: config) { result in
        if case .success(let data) = result {
          try? data.write(to: destURL)
        }
      }
    }

    func printDocument(webView: WKWebView) {
      let info = NSPrintInfo.shared
      info.topMargin = 36
      info.bottomMargin = 36
      info.leftMargin = 36
      info.rightMargin = 36
      let op = webView.printOperation(with: info)
      op.view?.frame = webView.bounds
      if let window = webView.window {
        op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
      } else {
        op.run()
      }
    }

    private static func jsonLiteral(_ value: Any) -> String? {
      if let string = value as? String {
        let data = try? JSONSerialization.data(withJSONObject: [string])
        guard let data, let arr = String(data: data, encoding: .utf8) else { return nil }
        return String(arr.dropFirst().dropLast())
      }
      guard let data = try? JSONSerialization.data(withJSONObject: value),
        let str = String(data: data, encoding: .utf8)
      else {
        return nil
      }
      return str
    }
  }
}
