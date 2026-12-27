import AppKit
import SwiftUI
import WebKit

struct WindowPinAccessor: NSViewRepresentable {
  let isPinned: Bool

  func makeNSView(context: Context) -> NSView {
    NSView()
  }

  func updateNSView(_ nsView: NSView, context: Context) {
    Task { @MainActor in
      nsView.window?.level = isPinned ? .floating : .normal
    }
  }
}

struct DocumentWebView: NSViewRepresentable {
  let document: DocumentModel
  let renderRevision: Int
  let diagramUpdateRevision: Int
  let zoomScale: Double
  let pendingScrollHeadingID: String?
  let findRequest: DocumentModel.FindRequest?
  let exportPDFTrigger: Int
  let exportPortableHTMLTrigger: Int
  let copyRichTextTrigger: Int
  let exportAnkiTrigger: Int
  let printTrigger: Int
  let fitStageTrigger: Int
  let ttsRequestTrigger: Int
  let isPresentationMode: Bool
  let isStudyMode: Bool
  let themeName: String
  let typography: String
  let hideCodeBlocks: Bool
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

    if document.hasDocument, let kind = document.kind {
      if let fileURL = document.fileURL {
        coordinator.schemeHandler.documentDirectory = fileURL.deletingLastPathComponent()
      } else {
        coordinator.schemeHandler.documentDirectory = nil
      }

      if coordinator.loadedRevision != renderRevision {
        coordinator.loadedRevision = renderRevision
        coordinator.loadedKind = kind
        coordinator.lastThemeName = themeName
        coordinator.lastTypography = typography
        coordinator.lastHideCode = hideCodeBlocks
        coordinator.lastPresentationMode = false
        coordinator.lastStudyMode = false
        coordinator.pushedDiagramRevision = -1
        coordinator.isPageReady = false
        coordinator.loadDocument(webView: webView, url: document.fileURL, kind: kind)
      } else {
        if coordinator.lastThemeName != themeName {
          coordinator.lastThemeName = themeName
          coordinator.applyThemeChange(webView: webView, kind: kind, themeName: themeName, isDarkMode: isDarkMode)
        }
        if coordinator.lastTypography != typography || coordinator.lastHideCode != hideCodeBlocks {
          coordinator.lastTypography = typography
          coordinator.lastHideCode = hideCodeBlocks
          coordinator.pushPreferences(webView: webView)
        }
      }

      if coordinator.isPageReady && coordinator.pushedDiagramRevision != diagramUpdateRevision {
        coordinator.pushDiagramResults(webView: webView)
      }

      if coordinator.isPageReady && coordinator.lastPresentationMode != isPresentationMode {
        coordinator.lastPresentationMode = isPresentationMode
        webView.evaluateJavaScript("window.VellumReader && window.VellumReader.setPresentationMode(\(isPresentationMode ? "true" : "false"));")
      }

      if coordinator.isPageReady && coordinator.lastStudyMode != isStudyMode {
        coordinator.lastStudyMode = isStudyMode
        webView.evaluateJavaScript("window.VellumReader && window.VellumReader.setStudyMode(\(isStudyMode ? "true" : "false"));")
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

    if coordinator.lastExportPDFTrigger != exportPDFTrigger {
      coordinator.lastExportPDFTrigger = exportPDFTrigger
      coordinator.exportPDF(webView: webView)
    }

    if coordinator.lastExportPortableHTMLTrigger != exportPortableHTMLTrigger {
      coordinator.lastExportPortableHTMLTrigger = exportPortableHTMLTrigger
      coordinator.exportPortableHTML(webView: webView)
    }

    if coordinator.lastCopyRichTextTrigger != copyRichTextTrigger {
      coordinator.lastCopyRichTextTrigger = copyRichTextTrigger
      coordinator.copyRichText(webView: webView)
    }

    if coordinator.lastExportAnkiTrigger != exportAnkiTrigger {
      coordinator.lastExportAnkiTrigger = exportAnkiTrigger
      coordinator.exportAnki(webView: webView)
    }

    if coordinator.lastPrintTrigger != printTrigger {
      coordinator.lastPrintTrigger = printTrigger
      coordinator.printDocument(webView: webView)
    }

    if coordinator.lastFitTrigger != fitStageTrigger {
      coordinator.lastFitTrigger = fitStageTrigger
      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.fitStage();")
    }

    if coordinator.lastTTSTrigger != ttsRequestTrigger {
      coordinator.lastTTSTrigger = ttsRequestTrigger
      coordinator.toggleReadAloud(webView: webView)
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
    var lastThemeName: String = "light"
    var lastTypography: String = "sans"
    var lastHideCode: Bool = false
    var lastPresentationMode: Bool = false
    var lastStudyMode: Bool = false
    var isPageReady: Bool = false
    var pushedDiagramRevision: Int = -1
    var lastFindRequestID: Int = -1
    var lastExportPDFTrigger: Int = 0
    var lastExportPortableHTMLTrigger: Int = 0
    var lastCopyRichTextTrigger: Int = 0
    var lastExportAnkiTrigger: Int = 0
    var lastPrintTrigger: Int = 0
    var lastFitTrigger: Int = 0
    var lastTTSTrigger: Int = 0

    init(parent: DocumentWebView) {
      self.parent = parent
    }

    func loadDocument(webView: WKWebView, url: URL?, kind: DocumentKind) {
      if kind == .html {
        if let url {
          let dir = url.deletingLastPathComponent()
          webView.loadFileURL(url, allowingReadAccessTo: dir)
        } else {
          webView.loadHTMLString(parent.document.rawText, baseURL: nil)
        }
      } else {
        let renderURL = URL(string: "\(VellumSchemeHandler.scheme)://\(VellumSchemeHandler.host)\(VellumSchemeHandler.renderPath)?v=\(loadedRevision)")!
        webView.load(URLRequest(url: renderURL))
      }
    }

    func applyThemeChange(webView: WKWebView, kind: DocumentKind, themeName: String, isDarkMode: Bool) {
      guard kind != .html else { return }
      let appearanceChanged = parent.isDarkMode != isDarkMode
      isPageReady = false
      if appearanceChanged {
        pushedDiagramRevision = -1
      }
      parent.document.updateEffectiveAppearance(isDark: isDarkMode)
      guard let literal = Self.jsonLiteral(themeName) else { return }
      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.setTheme(\(literal)); true;") { [weak self] _, _ in
        Task { @MainActor in
          guard let self else { return }
          self.isPageReady = true
          if self.pushedDiagramRevision != self.parent.document.diagramUpdateRevision {
            self.pushDiagramResults(webView: webView)
          }
        }
      }
    }

    func pushPreferences(webView: WKWebView) {
      let prefs: [String: Any] = [
        "theme": parent.themeName,
        "typography": parent.typography,
        "hideCodeBlocks": parent.hideCodeBlocks,
      ]
      guard let json = Self.jsonLiteral(prefs) else { return }
      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.setPreferences(\(json));")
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
      var payload: [String: Any] = [
        "mode": kind.rawValue,
        "theme": parent.themeName,
        "typography": parent.typography,
        "hideCodeBlocks": parent.hideCodeBlocks,
        "preserveScroll": doc.preserveScrollOnNextRender,
      ]

      switch kind {
      case .markdown:
        let pre = doc.preprocessed ?? MarkdownPreprocessor.preprocess(doc.rawText)
        payload["markdown"] = pre.markdownBody
        payload["frontmatter"] = pre.frontmatter.map { ["key": $0.key, "value": $0.value] }
      case .mermaid, .uml, .svg, .graphviz, .d2, .vegalite:
        payload["diagramSource"] = doc.rawText
      case .ipynb, .json, .jsonl, .csv, .diff:
        payload["rawText"] = doc.rawText
      case .html:
        return
      }

      guard let jsonString = Self.jsonLiteral(payload) else { return }

      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.renderPayload(\(jsonString)); true;") { [weak self] _, _ in
        Task { @MainActor in
          guard let self else { return }
          self.isPageReady = true
          self.pushDiagramResults(webView: webView)
          if self.parent.isStudyMode {
            webView.evaluateJavaScript("window.VellumReader && window.VellumReader.setStudyMode(true);")
          }
          if self.parent.isPresentationMode {
            webView.evaluateJavaScript("window.VellumReader && window.VellumReader.setPresentationMode(true);")
          }
        }
      }
    }

    func pushDiagramResults(webView: WKWebView) {
      let doc = parent.document
      guard let kind = doc.kind else { return }
      var didPush = false

      if kind == .uml, let result = doc.standaloneUMLResult {
        pushSingle(result, fn: "setStandaloneUML", webView: webView)
        didPush = true
      } else if kind == .graphviz, let result = doc.standaloneDOTResult {
        pushSingle(result, fn: "setStandaloneDOT", webView: webView)
        didPush = true
      } else if kind == .d2, let result = doc.standaloneD2Result {
        pushSingle(result, fn: "setStandaloneD2", webView: webView)
        didPush = true
      } else if kind == .markdown {
        if !doc.umlResults.isEmpty {
          pushMap(doc.umlResults, fn: "setEmbeddedUML", webView: webView)
          didPush = true
        }
        if !doc.dotResults.isEmpty {
          pushMap(doc.dotResults, fn: "setEmbeddedDOT", webView: webView)
          didPush = true
        }
        if !doc.d2Results.isEmpty {
          pushMap(doc.d2Results, fn: "setEmbeddedD2", webView: webView)
          didPush = true
        }
      }

      if didPush {
        pushedDiagramRevision = doc.diagramUpdateRevision
      }
    }

    private func pushSingle(_ result: DiagramRenderResult, fn: String, webView: WKWebView) {
      var obj: [String: Any] = ["source": result.source]
      if let svg = result.svg { obj["svg"] = svg }
      if let err = result.errorMessage { obj["errorMessage"] = err }
      if let json = Self.jsonLiteral(obj) {
        webView.evaluateJavaScript("window.VellumReader && window.VellumReader.\(fn)(\(json));")
      }
    }

    private func pushMap(_ map: [String: DiagramRenderResult], fn: String, webView: WKWebView) {
      for (blockID, result) in map {
        var obj: [String: Any] = ["source": result.source]
        if let svg = result.svg { obj["svg"] = svg }
        if let err = result.errorMessage { obj["errorMessage"] = err }
        if let idJSON = Self.jsonLiteral(blockID), let resJSON = Self.jsonLiteral(obj) {
          webView.evaluateJavaScript("window.VellumReader && window.VellumReader.\(fn)(\(idJSON), \(resJSON));")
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
          window.mermaid.initialize({ startOnLoad: false, theme: '\(initTheme)', securityLevel: 'strict' });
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
            let docRootDir = URL(fileURLWithPath: docDir.path, isDirectory: true)
            let allowedRoot = schemeHandler.allowedRootDirectory ?? docRootDir
            let relative = String(targetURL.path.dropFirst("/__doc__/".count))
            let decoded = relative.removingPercentEncoding ?? relative
            let localURL = URL(fileURLWithPath: decoded, relativeTo: docRootDir).standardizedFileURL
            if VellumSchemeHandler.isPathAllowed(localURL, inside: allowedRoot),
              DocumentKind.isSupported(url: localURL),
              FileManager.default.fileExists(atPath: localURL.path)
            {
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
      case "copyPNG":
        if let dataURL = dict["dataURL"] as? String,
          let data = Self.decodeDataURL(dataURL),
          let image = NSImage(data: data)
        {
          let pb = NSPasteboard.general
          pb.clearContents()
          pb.setData(data, forType: .png)
          pb.writeObjects([image])
        }
      case "saveDiagram":
        let svg = dict["svg"] as? String ?? ""
        let pngDataURL = dict["pngDataURL"] as? String ?? ""
        let defaultName = (dict["defaultName"] as? String ?? "diagram")
          .replacingOccurrences(of: " ", with: "-")
        saveDiagramPanel(svg: svg, pngDataURL: pngDataURL, defaultName: defaultName)
      case "toggleTask":
        if let index = dict["index"] as? Int {
          parent.document.toggleMarkdownTask(at: index)
        }
      case "findResults":
        parent.document.findMatchCurrent = dict["current"] as? Int ?? 0
        parent.document.findMatchTotal = dict["total"] as? Int ?? 0
      case "presentationClosed":
        parent.document.isPresentationMode = false
        lastPresentationMode = false
      case "studyClosed":
        parent.document.isStudyMode = false
        lastStudyMode = false
      case "exportAnkiTSV":
        if let tsv = dict["tsv"] as? String {
          saveTSVPanel(tsv)
        }
      case "toast":
        if let msg = dict["message"] as? String {
          parent.document.showToast(msg)
        }
      default:
        break
      }
    }

    private func saveDiagramPanel(svg: String, pngDataURL: String, defaultName: String) {
      let panel = NSSavePanel()
      panel.nameFieldStringValue = "\(defaultName).png"
      panel.allowedContentTypes = [.png, .svg]
      panel.allowsOtherFileTypes = false
      guard panel.runModal() == .OK, let dest = panel.url else { return }
      do {
        if dest.pathExtension.lowercased() == "svg" {
          try Data(svg.utf8).write(to: dest, options: .atomic)
        } else if let pngData = Self.decodeDataURL(pngDataURL) {
          try pngData.write(to: dest, options: .atomic)
        }
        parent.document.showToast("Saved \(dest.lastPathComponent)")
      } catch {
        parent.document.errorMessage = "Could not save diagram: \(error.localizedDescription)"
      }
    }

    private func saveTSVPanel(_ tsv: String) {
      guard !tsv.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        parent.document.showToast("No flashcards found in document")
        return
      }
      let baseName = parent.document.fileURL?.deletingPathExtension().lastPathComponent ?? "study-cards"
      let panel = NSSavePanel()
      panel.nameFieldStringValue = "\(baseName)-anki.tsv"
      guard panel.runModal() == .OK, let dest = panel.url else { return }
      do {
        try Data(tsv.utf8).write(to: dest, options: .atomic)
        parent.document.showToast("Exported Anki TSV")
      } catch {
        parent.document.errorMessage = "Could not export Anki TSV: \(error.localizedDescription)"
      }
    }

    func scrollToHeading(webView: WKWebView, id: String) {
      guard let literal = Self.jsonLiteral(id) else { return }
      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.scrollToHeading(\(literal));")
    }

    func runFind(webView: WKWebView, request: DocumentModel.FindRequest) {
      if request.clear {
        webView.evaluateJavaScript("window.VellumReader && window.VellumReader.clearFind();")
        return
      }
      guard let literal = Self.jsonLiteral(request.query) else { return }
      let backwards = request.backwards ? "true" : "false"
      webView.evaluateJavaScript("window.VellumReader && window.VellumReader.find(\(literal), \(backwards));")
    }

    func exportPDF(webView: WKWebView) {
      let baseName = parent.document.fileURL?.deletingPathExtension().lastPathComponent ?? "vellum-document"
      let panel = NSSavePanel()
      panel.allowedContentTypes = [.pdf]
      panel.nameFieldStringValue = "\(baseName).pdf"
      guard panel.runModal() == .OK, let destURL = panel.url else { return }

      let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
      info.jobDisposition = .save
      info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = destURL
      info.topMargin = 42
      info.bottomMargin = 42
      info.leftMargin = 42
      info.rightMargin = 42
      info.horizontalPagination = .fit
      info.verticalPagination = .automatic

      let op = webView.printOperation(with: info)
      op.showsPrintPanel = false
      op.showsProgressPanel = false
      if op.run() {
        parent.document.showToast("Exported PDF")
      } else {
        parent.document.errorMessage = "Failed to export paginated PDF to \(destURL.lastPathComponent)."
      }
    }

    func exportPortableHTML(webView: WKWebView) {
      let title = parent.document.windowTitle
      let baseName = parent.document.fileURL?.deletingPathExtension().lastPathComponent ?? "vellum-document"
      let panel = NSSavePanel()
      panel.allowedContentTypes = [.html]
      panel.nameFieldStringValue = "\(baseName).portable.html"
      guard panel.runModal() == .OK, let destURL = panel.url else { return }

      Task { @MainActor in
        do {
          let literal = Self.jsonLiteral(title) ?? "\"Document\""
          let result = try await webView.callAsyncJavaScript(
            "return await window.VellumReader.preparePortableHTML(\(literal));",
            arguments: [:],
            in: nil,
            contentWorld: .page
          )
          if let html = result as? String {
            try Data(html.utf8).write(to: destURL, options: .atomic)
            parent.document.showToast("Exported Portable HTML")
          }
        } catch {
          parent.document.errorMessage = "Could not export HTML: \(error.localizedDescription)"
        }
      }
    }

    func copyRichText(webView: WKWebView) {
      Task { @MainActor in
        do {
          let result = try await webView.callAsyncJavaScript(
            "return await window.VellumReader.prepareRichTextHTML();",
            arguments: [:],
            in: nil,
            contentWorld: .page
          )
          guard let dict = result as? [String: Any],
            let html = dict["html"] as? String
          else {
            return
          }
          let plain = dict["plainText"] as? String ?? ""
          let pb = NSPasteboard.general
          pb.clearContents()
          pb.setString(html, forType: .html)
          pb.setString(plain, forType: .string)
          if let htmlData = html.data(using: .utf8),
            let attr = try? NSAttributedString(
              data: htmlData,
              options: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue],
              documentAttributes: nil
            ),
            let rtfData = try? attr.data(from: NSRange(location: 0, length: attr.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
          {
            pb.setData(rtfData, forType: .rtf)
          }
          parent.document.showToast("Copied Rich Text")
        } catch {
          parent.document.errorMessage = "Could not copy rich text: \(error.localizedDescription)"
        }
      }
    }

    func exportAnki(webView: WKWebView) {
      webView.evaluateJavaScript("window.VellumReader ? window.VellumReader.exportAnkiTSV() : '';") { [weak self] value, _ in
        Task { @MainActor in
          guard let self, let tsv = value as? String else { return }
          self.saveTSVPanel(tsv)
        }
      }
    }

    func toggleReadAloud(webView: WKWebView) {
      let speech = parent.document.speech
      if speech.isSpeaking {
        speech.stop()
        webView.evaluateJavaScript("window.VellumReader && window.VellumReader.highlightReadingBlock(-1);")
        return
      }
      webView.evaluateJavaScript("window.VellumReader ? window.VellumReader.extractReadableBlocks() : [];") { [weak self] value, _ in
        Task { @MainActor in
          guard let self, let blocks = value as? [String], !blocks.isEmpty else {
            self?.parent.document.showToast("Nothing to read aloud")
            return
          }
          self.parent.document.speech.start(blocks: blocks) { activeIndex in
            let idx = activeIndex ?? -1
            webView.evaluateJavaScript("window.VellumReader && window.VellumReader.highlightReadingBlock(\(idx));")
          }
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

    private static func decodeDataURL(_ dataURL: String) -> Data? {
      guard let comma = dataURL.firstIndex(of: ",") else { return nil }
      let base64 = String(dataURL[dataURL.index(after: comma)...])
      return Data(base64Encoded: base64, options: .ignoreUnknownCharacters)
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
