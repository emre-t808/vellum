import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
  @Bindable var document: DocumentModel
  @Bindable var appState: AppState
  @Environment(\.colorScheme) private var systemColorScheme
  @Environment(\.controlActiveState) private var controlActiveState
  @Environment(\.openWindow) private var openWindow
  @State private var isDropTargeted = false

  private var effectiveIsDark: Bool {
    appState.theme.resolveIsDark(systemIsDark: systemColorScheme == .dark)
  }

  private var effectiveWebTheme: String {
    appState.theme.webThemeName(systemIsDark: systemColorScheme == .dark)
  }

  var body: some View {
    ZStack(alignment: .topTrailing) {
      if document.showContactSheet, let dir = document.contactSheetDirectory {
        ContactSheetView(
          directory: dir,
          onOpenFile: { url in document.open(url: url, isDarkMode: effectiveIsDark) },
          onBatchExport: { urls in document.presentBatchExport(for: urls) },
          onClose: { document.showContactSheet = false }
        )
      } else if document.hasDocument {
        HStack(spacing: 0) {
          if document.showOutline && !document.tocItems.isEmpty && !document.showSource {
            OutlineSidebar(items: document.tocItems) { id in
              document.scrollToHeading(id)
            }
          }

          if document.showSource {
            SourceCodeView(text: document.rawText) { saved in
              document.saveRawText(saved)
            }
          } else {
            DocumentWebView(
              document: document,
              renderRevision: document.renderRevision,
              diagramUpdateRevision: document.diagramUpdateRevision,
              zoomScale: document.zoomScale,
              pendingScrollHeadingID: document.pendingScrollHeadingID,
              findRequest: document.findRequest,
              exportPDFTrigger: document.exportPDFTrigger,
              exportPortableHTMLTrigger: document.exportPortableHTMLTrigger,
              copyRichTextTrigger: document.copyRichTextTrigger,
              exportAnkiTrigger: document.exportAnkiTrigger,
              printTrigger: document.printTrigger,
              fitStageTrigger: document.fitStageTrigger,
              ttsRequestTrigger: document.ttsRequestTrigger,
              isPresentationMode: document.isPresentationMode,
              isStudyMode: document.isStudyMode,
              themeName: effectiveWebTheme,
              typography: appState.typography.rawValue,
              hideCodeBlocks: appState.hideCodeBlocks,
              isDarkMode: effectiveIsDark,
              onNavigateLocalFile: { url in
                document.open(url: url, isDarkMode: effectiveIsDark)
              }
            )
          }
        }
      } else {
        WelcomeView(
          isTargeted: isDropTargeted,
          recentFiles: appState.recentFileURLs,
          onOpenFile: { document.presentOpenPanel() },
          onRenderClipboard: { document.openClipboard(isDarkMode: effectiveIsDark) },
          onOpenURL: { url in document.open(url: url, isDarkMode: effectiveIsDark) },
          onOpenShowcase: { document.openShowcase() }
        )
      }

      if document.showFindBar && document.hasDocument && !document.showSource && !document.showContactSheet {
        FindBarView(document: document)
          .padding(.top, 12)
          .padding(.trailing, 16)
      }

      if document.speech.isSpeaking {
        HStack(spacing: 8) {
          Image(systemName: "waveform")
            .foregroundStyle(Color.accentColor)
          Text(document.speech.isPaused ? "Paused" : "Reading aloud")
            .font(.system(size: 12, weight: .medium))
          Button {
            document.speech.togglePause()
          } label: {
            Image(systemName: document.speech.isPaused ? "play.fill" : "pause.fill")
              .font(.system(size: 11))
          }
          .buttonStyle(.borderless)
          Button {
            document.ttsRequestTrigger += 1
          } label: {
            Image(systemName: "xmark")
              .font(.system(size: 10.5, weight: .semibold))
          }
          .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        .padding(.top, 12)
        .padding(.trailing, document.showFindBar ? 290 : 16)
      }

      if isDropTargeted && (document.hasDocument || document.showContactSheet) {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [8, 5]))
          .padding(10)
          .allowsHitTesting(false)
      }

      if let toast = document.toastMessage {
        Text(toast)
          .font(.system(size: 12.5, weight: .medium))
          .foregroundStyle(Color(nsColor: .textBackgroundColor))
          .padding(.horizontal, 14)
          .padding(.vertical, 7)
          .background(Color.primary.opacity(0.88), in: Capsule())
          .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
          .padding(18)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
          .allowsHitTesting(false)
      }

      if let errorMessage = document.errorMessage {
        HStack(spacing: 10) {
          Image(systemName: "exclamationmark.triangle")
            .foregroundStyle(.orange)
          Text(errorMessage)
            .font(.system(size: 12.5))
            .lineLimit(2)
          Button {
            document.errorMessage = nil
          } label: {
            Image(systemName: "xmark")
              .font(.system(size: 10.5, weight: .semibold))
          }
          .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
      }
    }
    .background(WindowPinAccessor(isPinned: document.isPinnedOnTop))
    .navigationTitle(document.windowTitle)
    .toolbar {
      if let kind = document.kind, !document.showContactSheet {
        ToolbarItem(placement: .navigation) {
          KindBadgeView(kind: kind)
        }
      }

      if document.canGoBack || document.canGoForward {
        ToolbarItem(placement: .navigation) {
          HStack(spacing: 2) {
            Button { document.goBack() } label: { Image(systemName: "chevron.left") }
              .disabled(!document.canGoBack)
              .help("Back (⌘[)")
            Button { document.goForward() } label: { Image(systemName: "chevron.right") }
              .disabled(!document.canGoForward)
              .help("Forward (⌘])")
          }
        }
      }

      ToolbarItemGroup(placement: .primaryAction) {
        if document.siblingCount > 1 && !document.showContactSheet {
          HStack(spacing: 2) {
            Button { document.openPreviousSibling() } label: {
              Image(systemName: "arrow.left")
            }
            .help("Previous File in Folder (⌥←)")
            Text("\(document.siblingIndex + 1)/\(document.siblingCount)")
              .font(.system(size: 10.5, design: .monospaced))
              .foregroundStyle(.secondary)
            Button { document.openNextSibling() } label: {
              Image(systemName: "arrow.right")
            }
            .help("Next File in Folder (⌥→)")
          }
        }

        if document.currentDirectoryURL != nil {
          Button {
            document.showContactSheet.toggle()
          } label: {
            Image(systemName: "square.grid.2x2")
          }
          .help("Folder Contact Sheet (⌘G)")
          .symbolVariant(document.showContactSheet ? .fill : .none)
        }

        if !document.tocItems.isEmpty && !document.showContactSheet {
          Button {
            document.showOutline.toggle()
          } label: {
            Image(systemName: "sidebar.left")
          }
          .help("Toggle Outline (⌘⇧O)")
          .symbolVariant(document.showOutline ? .fill : .none)
        }

        if document.hasDocument && !document.showContactSheet {
          Button {
            document.showSource.toggle()
          } label: {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
          }
          .help("Toggle Source (⌘⇧S)")
        }

        Button {
          appState.theme = appState.theme.next
        } label: {
          Image(systemName: appState.theme.symbolName)
        }
        .help("Theme: \(appState.theme.label) (⌘⇧T)")

        Button {
          document.presentOpenPanel()
        } label: {
          Image(systemName: "folder")
        }
        .help("Open File or Folder (⌘O)")

        Menu {
          if document.isEphemeral {
            Button("Save Clipboard Document As…") { document.saveEphemeralAs() }
            Divider()
          }
          Button("Render Clipboard") { document.openClipboard(isDarkMode: effectiveIsDark) }
          Button("Reload") { document.reload(preserveScroll: true) }
            .disabled(document.fileURL == nil)

          Divider()

          Button("Copy Rich Text (with PNG Diagrams)") { document.copyRichTextTrigger += 1 }
            .disabled(!document.hasDocument)
          Button("Export PDF…") { document.exportPDFTrigger += 1 }
            .disabled(!document.hasDocument)
          Button("Export Portable HTML…") { document.exportPortableHTMLTrigger += 1 }
            .disabled(!document.hasDocument)
          Button("Batch Export Folder…") { document.presentBatchExport() }
            .disabled(document.currentDirectoryURL == nil)
          Button("Print…") { document.printTrigger += 1 }
            .disabled(!document.hasDocument)

          Divider()

          Toggle("Presentation Mode", isOn: $document.isPresentationMode)
            .disabled(document.kind != .markdown)
          Toggle("Study / Recall Mode", isOn: $document.isStudyMode)
            .disabled(document.kind != .markdown)
          Button(document.speech.isSpeaking ? "Stop Reading Aloud" : "Read Aloud") {
            document.ttsRequestTrigger += 1
          }
          .disabled(!document.hasDocument || document.kind?.isDiagramStage == true)
          Toggle("Hide Code Blocks (Clean View)", isOn: $appState.hideCodeBlocks)
          Toggle("Float Window on Top", isOn: $document.isPinnedOnTop)

          Divider()

          Menu("Open Sample") {
            Button("Showcase (MD + Math + Mermaid + UML + DOT)") { document.openSample(named: "showcase.md") }
            Button("Interactive Page (HTML)") { document.openSample(named: "sample.html") }
            Button("Architecture Graph (Mermaid)") { document.openSample(named: "architecture.mmd") }
            Button("Class & Sequence (PlantUML)") { document.openSample(named: "sequence-and-class.puml") }
            Button("Jupyter Notebook (.ipynb)") { document.openSample(named: "notebook.ipynb") }
            Button("AI Eval Trace (.jsonl)") { document.openSample(named: "eval-trace.jsonl") }
            Button("Metrics Table (.csv)") { document.openSample(named: "metrics.csv") }
            Button("Code Patch (.diff)") { document.openSample(named: "changes.diff") }
            Button("Graphviz (.dot)") { document.openSample(named: "graph.dot") }
            Button("Vega-Lite Chart (.vl.json)") { document.openSample(named: "chart.vl.json") }
          }
        } label: {
          Image(systemName: "ellipsis.circle")
        }
        .help("More Actions")
      }
    }
    .sheet(isPresented: $document.showBatchExport) {
      BatchExportView(
        urls: document.batchExportURLs,
        isDarkMode: effectiveIsDark,
        onDismiss: { document.showBatchExport = false }
      )
    }
    .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
      handleDrop(providers: providers)
    }
    .onChange(of: effectiveIsDark, initial: true) { _, newValue in
      document.updateEffectiveAppearance(isDark: newValue)
    }
    .onChange(of: appState.pendingOpenItems, initial: true) { _, _ in
      consumePendingItemIfReady()
    }
    .onChange(of: controlActiveState) { _, _ in
      consumePendingItemIfReady()
    }
  }

  private func consumePendingItemIfReady() {
    guard (!document.hasDocument && !document.showContactSheet) || controlActiveState == .key else { return }
    guard let item = appState.consumePendingItem() else { return }
    switch item {
    case .file(let url):
      document.open(url: url, isDarkMode: effectiveIsDark)
    case .folder(let url):
      document.openFolder(url)
    case .clipboard:
      document.openClipboard(isDarkMode: effectiveIsDark)
    }
    if !appState.pendingOpenItems.isEmpty {
      openWindow(id: "document")
    }
  }

  private func handleDrop(providers: [NSItemProvider]) -> Bool {
    let urlProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
    guard !urlProviders.isEmpty else { return false }

    for (index, provider) in urlProviders.enumerated() {
      provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
        let url: URL?
        if let data = item as? Data {
          url = URL(dataRepresentation: data, relativeTo: nil)
        } else if let direct = item as? URL {
          url = direct
        } else {
          url = nil
        }
        guard let url else { return }
        Task { @MainActor in
          if index == 0 {
            document.open(url: url, isDarkMode: effectiveIsDark)
          } else {
            appState.queueOpen(urls: [url])
          }
        }
      }
    }
    return true
  }
}
