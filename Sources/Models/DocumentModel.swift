import AppKit
import Foundation
import Observation

@Observable
@MainActor
final class DocumentModel {
  var fileURL: URL?
  var isEphemeral: Bool = false
  var ephemeralTitle: String = "Clipboard"
  var kind: DocumentKind?
  var rawText: String = ""
  var preprocessed: PreprocessedMarkdown?
  var tocItems: [TOCItem] = []

  var umlResults: [String: DiagramRenderResult] = [:]
  var dotResults: [String: DiagramRenderResult] = [:]
  var d2Results: [String: DiagramRenderResult] = [:]
  var standaloneUMLResult: DiagramRenderResult?
  var standaloneDOTResult: DiagramRenderResult?
  var standaloneD2Result: DiagramRenderResult?

  var isLoading: Bool = false
  var errorMessage: String?
  var toastMessage: String?

  var zoomScale: Double = 1.0
  var showSource: Bool = false
  var showOutline: Bool = false
  var showFindBar: Bool = false
  var findQuery: String = ""
  var findMatchCurrent: Int = 0
  var findMatchTotal: Int = 0

  var isPresentationMode: Bool = false
  var isStudyMode: Bool = false
  var showContactSheet: Bool = false
  var contactSheetDirectory: URL?
  var showBatchExport: Bool = false
  var batchExportURLs: [URL] = []
  var isPinnedOnTop: Bool = false

  var wordCount: Int = 0
  var readingMinutes: Int = 0

  // History & folder browsing
  var backStack: [URL] = []
  var forwardStack: [URL] = []
  var siblingIndex: Int = 0
  var siblingCount: Int = 0

  var renderRevision: Int = 0
  var preserveScrollOnNextRender: Bool = false
  var diagramUpdateRevision: Int = 0
  var umlUpdateRevision: Int { diagramUpdateRevision }
  var pendingScrollHeadingID: String?
  var findRequest: FindRequest?
  var exportPDFTrigger: Int = 0
  var exportPortableHTMLTrigger: Int = 0
  var copyRichTextTrigger: Int = 0
  var exportAnkiTrigger: Int = 0
  var printTrigger: Int = 0
  var fitStageTrigger: Int = 0
  var ttsRequestTrigger: Int = 0

  let speech = SpeechController()

  struct FindRequest: Equatable, Sendable {
    let id: Int
    let query: String
    let backwards: Bool
    let clear: Bool
  }

  private var findCounter = 0
  private var currentIsDarkMode = false
  private var diagramTask: Task<Void, Never>?
  private var toastTask: Task<Void, Never>?
  private var watcher: FileWatcher?

  init() {
    self.watcher = FileWatcher { [weak self] in
      self?.reload(preserveScroll: true)
    }
  }

  var hasDocument: Bool {
    fileURL != nil || isEphemeral
  }

  var windowTitle: String {
    if isEphemeral { return ephemeralTitle }
    guard let url = fileURL else {
      if let dir = contactSheetDirectory, showContactSheet {
        return dir.lastPathComponent
      }
      return "Vellum"
    }
    return url.lastPathComponent
  }

  var currentDirectoryURL: URL? {
    fileURL?.deletingLastPathComponent() ?? contactSheetDirectory
  }

  var canGoBack: Bool { !backStack.isEmpty }
  var canGoForward: Bool { !forwardStack.isEmpty }

  func showToast(_ message: String) {
    toastTask?.cancel()
    toastMessage = message
    toastTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 1_800_000_000)
      guard !Task.isCancelled else { return }
      self?.toastMessage = nil
    }
  }

  func updateEffectiveAppearance(isDark: Bool) {
    let changed = currentIsDarkMode != isDark
    currentIsDarkMode = isDark
    guard changed, let kind else { return }
    let hasEmbedded = !(preprocessed?.umlBlocks.isEmpty ?? true)
      || !(preprocessed?.dotBlocks.isEmpty ?? true)
      || !(preprocessed?.d2Blocks.isEmpty ?? true)
    if kind == .uml || kind == .graphviz || kind == .d2 || (kind == .markdown && hasEmbedded) {
      resetDiagramResults()
      startDiagramRendering(isDarkMode: isDark)
    }
  }

  func open(url: URL, isDarkMode: Bool? = nil, recordHistory: Bool = true) {
    let standardized = url.standardizedFileURL
    var isDir: ObjCBool = false
    if FileManager.default.fileExists(atPath: standardized.path, isDirectory: &isDir), isDir.boolValue {
      openFolder(standardized)
      return
    }

    if let isDarkMode {
      currentIsDarkMode = isDarkMode
    }

    do {
      let text = try Self.readTextFile(at: standardized)
      if recordHistory, let current = fileURL, current.standardizedFileURL != standardized, !isEphemeral {
        backStack.append(current)
        if backStack.count > 40 { backStack.removeFirst() }
        forwardStack.removeAll()
      }

      speech.stop()
      showContactSheet = false
      isPresentationMode = false
      isStudyMode = false
      isEphemeral = false
      let detected = DocumentKind.detect(url: standardized, content: text)
      fileURL = standardized
      contactSheetDirectory = standardized.deletingLastPathComponent()
      kind = detected
      rawText = text
      errorMessage = nil
      tocItems = []
      resetDiagramResults()
      preserveScrollOnNextRender = false
      preprocessed = detected == .markdown ? MarkdownPreprocessor.preprocess(text) : nil
      updateStats(for: text, kind: detected)
      updateSiblingPosition(for: standardized)
      renderRevision += 1
      watcher?.watch(url: standardized)
      AppState.shared.recordRecent(standardized)
      startDiagramRendering(isDarkMode: currentIsDarkMode)
    } catch {
      errorMessage = "Could not open \(standardized.lastPathComponent): \(error.localizedDescription)"
    }
  }

  func openFolder(_ directory: URL) {
    speech.stop()
    contactSheetDirectory = directory.standardizedFileURL
    showContactSheet = true
    errorMessage = nil
  }

  func openClipboard(isDarkMode: Bool? = nil) {
    guard let text = NSPasteboard.general.string(forType: .string),
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else {
      showToast("Clipboard is empty")
      return
    }
    if let isDarkMode {
      currentIsDarkMode = isDarkMode
    }
    speech.stop()
    watcher?.stop()
    showContactSheet = false
    isPresentationMode = false
    isStudyMode = false
    fileURL = nil
    isEphemeral = true
    let detected = DocumentKind.sniff(content: text)
    ephemeralTitle = "Clipboard (\(detected.badgeLabel))"
    kind = detected
    rawText = text
    errorMessage = nil
    tocItems = []
    resetDiagramResults()
    preserveScrollOnNextRender = false
    preprocessed = detected == .markdown ? MarkdownPreprocessor.preprocess(text) : nil
    updateStats(for: text, kind: detected)
    siblingIndex = 0
    siblingCount = 0
    renderRevision += 1
    startDiagramRendering(isDarkMode: currentIsDarkMode)
  }

  func saveEphemeralAs() {
    guard isEphemeral, let kind else { return }
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "clipboard.\(kind.preferredFileExtension)"
    guard panel.runModal() == .OK, let destURL = panel.url else { return }
    do {
      try Data(rawText.utf8).write(to: destURL, options: .atomic)
      open(url: destURL, isDarkMode: currentIsDarkMode, recordHistory: false)
      showToast("Saved \(destURL.lastPathComponent)")
    } catch {
      errorMessage = "Could not save file: \(error.localizedDescription)"
    }
  }

  func goBack() {
    guard let previous = backStack.popLast() else { return }
    if let current = fileURL {
      forwardStack.append(current)
    }
    open(url: previous, isDarkMode: currentIsDarkMode, recordHistory: false)
  }

  func goForward() {
    guard let next = forwardStack.popLast() else { return }
    if let current = fileURL {
      backStack.append(current)
    }
    open(url: next, isDarkMode: currentIsDarkMode, recordHistory: false)
  }

  func openNextSibling() {
    guard let url = fileURL, let next = FolderNavigator.sibling(of: url, offset: 1) else { return }
    open(url: next.url, isDarkMode: currentIsDarkMode)
  }

  func openPreviousSibling() {
    guard let url = fileURL, let prev = FolderNavigator.sibling(of: url, offset: -1) else { return }
    open(url: prev.url, isDarkMode: currentIsDarkMode)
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
      updateStats(for: text, kind: detected)
      resetDiagramResults()
      renderRevision += 1
      startDiagramRendering(isDarkMode: currentIsDarkMode)
    } catch {
      errorMessage = "Could not reload \(url.lastPathComponent): \(error.localizedDescription)"
    }
  }

  func toggleMarkdownTask(at index: Int) {
    guard kind == .markdown,
      let updated = MarkdownPreprocessor.toggleTaskCheckbox(in: rawText, taskIndex: index)
    else {
      return
    }
    rawText = updated
    preprocessed = MarkdownPreprocessor.preprocess(updated)
    if let url = fileURL, !isEphemeral {
      do {
        try Data(updated.utf8).write(to: url, options: .atomic)
      } catch {
        errorMessage = "Could not update checkbox: \(error.localizedDescription)"
      }
    }
  }

  func saveRawText(_ newText: String) {
    guard let detectedKind = kind else { return }
    rawText = newText
    preprocessed = detectedKind == .markdown ? MarkdownPreprocessor.preprocess(newText) : nil
    updateStats(for: newText, kind: detectedKind)
    if let url = fileURL, !isEphemeral {
      do {
        try Data(newText.utf8).write(to: url, options: .atomic)
        showToast("Saved \(url.lastPathComponent)")
      } catch {
        errorMessage = "Could not save file: \(error.localizedDescription)"
        return
      }
    }
    preserveScrollOnNextRender = true
    resetDiagramResults()
    renderRevision += 1
    startDiagramRendering(isDarkMode: currentIsDarkMode)
  }

  func openSample(named filename: String) {
    let nsName = filename as NSString
    let ext = nsName.pathExtension
    let base = nsName.deletingPathExtension
    guard let url = Bundle.main.url(
      forResource: base,
      withExtension: ext,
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
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = true
    panel.message = "Choose a document, diagram, notebook, data file, or folder"
    panel.allowedContentTypes = []
    if panel.runModal() == .OK, !panel.urls.isEmpty {
      let first = panel.urls[0]
      let rest = Array(panel.urls.dropFirst())
      if !rest.isEmpty {
        AppState.shared.queueOpen(urls: rest)
      }
      open(url: first)
    }
  }

  func presentBatchExport(for urls: [URL]? = nil) {
    let targets = urls ?? (currentDirectoryURL.map { FolderNavigator.supportedFiles(in: $0) } ?? [])
    guard !targets.isEmpty else {
      showToast("No supported files to export")
      return
    }
    batchExportURLs = targets
    showBatchExport = true
  }

  func scrollToHeading(_ id: String) {
    pendingScrollHeadingID = id
  }

  func triggerFindNext() {
    guard !findQuery.isEmpty else {
      findMatchCurrent = 0
      findMatchTotal = 0
      return
    }
    findCounter += 1
    findRequest = FindRequest(id: findCounter, query: findQuery, backwards: false, clear: false)
  }

  func triggerFindPrevious() {
    guard !findQuery.isEmpty else {
      findMatchCurrent = 0
      findMatchTotal = 0
      return
    }
    findCounter += 1
    findRequest = FindRequest(id: findCounter, query: findQuery, backwards: true, clear: false)
  }

  func clearFindHighlights() {
    findMatchCurrent = 0
    findMatchTotal = 0
    findCounter += 1
    findRequest = FindRequest(id: findCounter, query: "", backwards: false, clear: true)
  }

  func closeFindBar() {
    showFindBar = false
    clearFindHighlights()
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
    startDiagramRendering(isDarkMode: isDarkMode)
  }

  func startDiagramRendering(isDarkMode: Bool) {
    diagramTask?.cancel()
    guard let kind else { return }

    let revision = renderRevision
    let source = rawText

    if kind == .uml {
      isLoading = true
      diagramTask = Task { [weak self] in
        let result = await PlantUMLRenderer.shared.render(source: source, isDarkMode: isDarkMode)
        guard !Task.isCancelled, let self, self.renderRevision == revision else { return }
        self.standaloneUMLResult = result
        self.isLoading = false
        self.diagramUpdateRevision += 1
      }
      return
    }

    if kind == .graphviz {
      isLoading = true
      diagramTask = Task { [weak self] in
        let result = await GraphvizRenderer.shared.render(source: source, isDarkMode: isDarkMode)
        guard !Task.isCancelled, let self, self.renderRevision == revision else { return }
        self.standaloneDOTResult = result
        self.isLoading = false
        self.diagramUpdateRevision += 1
      }
      return
    }

    if kind == .d2 {
      isLoading = true
      diagramTask = Task { [weak self] in
        let result = await D2Renderer.shared.render(source: source, isDarkMode: isDarkMode)
        guard !Task.isCancelled, let self, self.renderRevision == revision else { return }
        self.standaloneD2Result = result
        self.isLoading = false
        self.diagramUpdateRevision += 1
      }
      return
    }

    if kind == .markdown, let pre = preprocessed,
      (!pre.umlBlocks.isEmpty || !pre.dotBlocks.isEmpty || !pre.d2Blocks.isEmpty)
    {
      isLoading = true
      diagramTask = Task { [weak self] in
        async let uml = PlantUMLRenderer.shared.renderBatch(pre.umlBlocks, isDarkMode: isDarkMode)
        async let dot = GraphvizRenderer.shared.renderBatch(pre.dotBlocks, isDarkMode: isDarkMode)
        async let d2 = D2Renderer.shared.renderBatch(pre.d2Blocks, isDarkMode: isDarkMode)
        let (uRes, gRes, dRes) = await (uml, dot, d2)
        guard !Task.isCancelled, let self, self.renderRevision == revision else { return }
        self.umlResults = uRes
        self.dotResults = gRes
        self.d2Results = dRes
        self.isLoading = false
        self.diagramUpdateRevision += 1
      }
      return
    }

    isLoading = false
  }

  private func resetDiagramResults() {
    umlResults = [:]
    dotResults = [:]
    d2Results = [:]
    standaloneUMLResult = nil
    standaloneDOTResult = nil
    standaloneD2Result = nil
  }

  private func updateSiblingPosition(for url: URL) {
    if let pos = FolderNavigator.position(of: url) {
      siblingIndex = pos.index
      siblingCount = pos.total
    } else {
      siblingIndex = 0
      siblingCount = 0
    }
  }

  private func updateStats(for text: String, kind: DocumentKind) {
    if kind == .markdown {
      wordCount = MarkdownPreprocessor.estimateWordCount(for: text)
      readingMinutes = MarkdownPreprocessor.estimateReadingMinutes(for: text)
    } else {
      wordCount = 0
      readingMinutes = 0
    }
  }

  static func readTextFile(at url: URL) throws -> String {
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
