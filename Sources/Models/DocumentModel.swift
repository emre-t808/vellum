import AppKit
import Foundation
import Observation

@Observable
@MainActor
final class DocumentModel {
  var fileURL: URL?
  var kind: DocumentKind?
  var rawText: String = ""
  var preprocessed: PreprocessedMarkdown?
  var tocItems: [TOCItem] = []
  var umlResults: [String: PlantUMLRenderResult] = [:]
  var standaloneUMLResult: PlantUMLRenderResult?
  var isLoading: Bool = false
  var errorMessage: String?

  var zoomScale: Double = 1.0
  var showSource: Bool = false
  var showOutline: Bool = false
  var showFindBar: Bool = false
  var findQuery: String = ""

  var renderRevision: Int = 0
  var preserveScrollOnNextRender: Bool = false
  var umlUpdateRevision: Int = 0
  var pendingScrollHeadingID: String?
  var findRequest: FindRequest?
  var exportPDFTrigger: Int = 0
  var printTrigger: Int = 0
  var fitStageTrigger: Int = 0

  struct FindRequest: Equatable, Sendable {
    let id: Int
    let query: String
    let backwards: Bool
    let clear: Bool
  }

  private var findCounter = 0
  private var currentIsDarkMode = false
  private var umlTask: Task<Void, Never>?
  private var watcher: FileWatcher?

  init() {
    self.watcher = FileWatcher { [weak self] in
      self?.reload(preserveScroll: true)
    }
  }

  var windowTitle: String {
    guard let url = fileURL else { return "Vellum" }
    return url.lastPathComponent
  }

  func updateEffectiveAppearance(isDark: Bool) {
    let changed = currentIsDarkMode != isDark
    currentIsDarkMode = isDark
    guard changed, let kind else { return }
    if kind == .uml || (kind == .markdown && !(preprocessed?.umlBlocks.isEmpty ?? true)) {
      umlResults = [:]
      standaloneUMLResult = nil
      startUMLRendering(isDarkMode: isDark)
    }
  }

  func open(url: URL, isDarkMode: Bool? = nil) {
    let standardized = url.standardizedFileURL
    if let isDarkMode {
      currentIsDarkMode = isDarkMode
    }

    do {
      let text = try Self.readTextFile(at: standardized)
      let detected = DocumentKind.detect(url: standardized, content: text)
      fileURL = standardized
      kind = detected
      rawText = text
      errorMessage = nil
      tocItems = []
      umlResults = [:]
      standaloneUMLResult = nil
      preserveScrollOnNextRender = false
      preprocessed = detected == .markdown ? MarkdownPreprocessor.preprocess(text) : nil
      renderRevision += 1
      watcher?.watch(url: standardized)
      AppState.shared.recordRecent(standardized)
      startUMLRendering(isDarkMode: currentIsDarkMode)
    } catch {
      errorMessage = "Could not open \(standardized.lastPathComponent): \(error.localizedDescription)"
    }
  }

  func reload(preserveScroll: Bool) {
    guard let url = fileURL else { return }
    do {
      let text = try Self.readTextFile(at: url)
      if preserveScroll && text == rawText {
        return
      }
      let detected = DocumentKind.detect(url: url, content: text)
      kind = detected
      rawText = text
      errorMessage = nil
      preserveScrollOnNextRender = preserveScroll
      preprocessed = detected == .markdown ? MarkdownPreprocessor.preprocess(text) : nil
      umlResults = [:]
      standaloneUMLResult = nil
      renderRevision += 1
      startUMLRendering(isDarkMode: currentIsDarkMode)
    } catch {
      errorMessage = "Could not reload \(url.lastPathComponent): \(error.localizedDescription)"
    }
  }

  func openSample(named filename: String) {
    guard let url = Bundle.main.url(
      forResource: (filename as NSString).deletingPathExtension,
      withExtension: (filename as NSString).pathExtension,
      subdirectory: "Samples"
    ) else {
      errorMessage = "Sample file not found: \(filename)"
      return
    }
    open(url: url)
  }

  func openShowcase() {
    openSample(named: "showcase.md")
  }

  func presentOpenPanel() {
    let panel = NSOpenPanel()
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    panel.message = "Choose a Markdown, HTML, Mermaid, or UML file"
    panel.allowedContentTypes = []
    if panel.runModal() == .OK, let url = panel.url {
      open(url: url)
    }
  }

  func scrollToHeading(_ id: String) {
    pendingScrollHeadingID = id
  }

  func triggerFindNext() {
    guard !findQuery.isEmpty else { return }
    findCounter += 1
    findRequest = FindRequest(id: findCounter, query: findQuery, backwards: false, clear: false)
  }

  func triggerFindPrevious() {
    guard !findQuery.isEmpty else { return }
    findCounter += 1
    findRequest = FindRequest(id: findCounter, query: findQuery, backwards: true, clear: false)
  }

  func closeFindBar() {
    showFindBar = false
    findCounter += 1
    findRequest = FindRequest(id: findCounter, query: "", backwards: false, clear: true)
  }

  func zoomIn() {
    zoomScale = min(2.5, (zoomScale + 0.1).rounded(toPlaces: 2))
  }

  func zoomOut() {
    zoomScale = max(0.5, (zoomScale - 0.1).rounded(toPlaces: 2))
  }

  func resetZoom() {
    zoomScale = 1.0
    fitStageTrigger += 1
  }

  func startUMLRendering(isDarkMode: Bool) {
    umlTask?.cancel()
    guard let kind else { return }

    if kind == .uml {
      let source = rawText
      let revision = renderRevision
      isLoading = true
      umlTask = Task { [weak self] in
        let result = await PlantUMLRenderer.shared.render(source: source, isDarkMode: isDarkMode)
        guard !Task.isCancelled, let self, self.renderRevision == revision else { return }
        self.standaloneUMLResult = result
        self.isLoading = false
        self.umlUpdateRevision += 1
      }
      return
    }

    if kind == .markdown, let blocks = preprocessed?.umlBlocks, !blocks.isEmpty {
      let revision = renderRevision
      isLoading = true
      umlTask = Task { [weak self] in
        let results = await PlantUMLRenderer.shared.renderBatch(blocks, isDarkMode: isDarkMode)
        guard !Task.isCancelled, let self, self.renderRevision == revision else { return }
        self.umlResults = results
        self.isLoading = false
        self.umlUpdateRevision += 1
      }
      return
    }

    isLoading = false
  }

  private static func readTextFile(at url: URL) throws -> String {
    let data = try Data(contentsOf: url)
    if let utf8 = String(data: data, encoding: .utf8) {
      return utf8
    }
    if let latin1 = String(data: data, encoding: .isoLatin1) {
      return latin1
    }
    if let macRoman = String(data: data, encoding: .macOSRoman) {
      return macRoman
    }
    throw CocoaError(.fileReadInapplicableStringEncoding)
  }
}

private extension Double {
  func rounded(toPlaces places: Int) -> Double {
    let divisor = pow(10.0, Double(places))
    return (self * divisor).rounded() / divisor
  }
}
