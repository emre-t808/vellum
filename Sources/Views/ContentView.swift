import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
  @Bindable var document: DocumentModel
  @Bindable var appState: AppState
  @Environment(\.colorScheme) private var systemColorScheme
  @Environment(\.controlActiveState) private var controlActiveState
  @State private var isDropTargeted = false

  private var effectiveIsDark: Bool {
    appState.theme.resolveIsDark(systemIsDark: systemColorScheme == .dark)
  }

  var body: some View {
    ZStack(alignment: .topTrailing) {
      if document.fileURL != nil {
        HStack(spacing: 0) {
          if document.showOutline && document.kind == .markdown && !document.tocItems.isEmpty && !document.showSource {
            OutlineSidebar(items: document.tocItems) { id in
              document.scrollToHeading(id)
            }
          }

          if document.showSource {
            SourceCodeView(text: document.rawText)
          } else {
            DocumentWebView(
              document: document,
              renderRevision: document.renderRevision,
              umlUpdateRevision: document.umlUpdateRevision,
              zoomScale: document.zoomScale,
              pendingScrollHeadingID: document.pendingScrollHeadingID,
              findRequest: document.findRequest,
              exportPDFTrigger: document.exportPDFTrigger,
              printTrigger: document.printTrigger,
              fitStageTrigger: document.fitStageTrigger,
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
          onOpenURL: { url in document.open(url: url, isDarkMode: effectiveIsDark) },
          onOpenShowcase: { document.openShowcase() }
        )
      }

      if document.showFindBar && document.fileURL != nil && !document.showSource {
        FindBarView(document: document)
          .padding(.top, 12)
          .padding(.trailing, 16)
      }

      if isDropTargeted && document.fileURL != nil {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [8, 5]))
          .padding(10)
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
    .navigationTitle(document.windowTitle)
    .toolbar {
      if let kind = document.kind {
        ToolbarItem(placement: .navigation) {
          KindBadgeView(kind: kind)
        }
      }

      ToolbarItemGroup(placement: .primaryAction) {
        if document.kind == .markdown && !document.tocItems.isEmpty {
          Button {
            document.showOutline.toggle()
          } label: {
            Image(systemName: "sidebar.left")
          }
          .help("Toggle Outline (⌘⇧O)")
          .symbolVariant(document.showOutline ? .fill : .none)
        }

        if document.fileURL != nil {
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
        .help("Open File (⌘O)")

        Menu {
          Button("Reload") {
            document.reload(preserveScroll: true)
          }
          .disabled(document.fileURL == nil)

          Button("Export PDF…") {
            document.exportPDFTrigger += 1
          }
          .disabled(document.fileURL == nil)

          Button("Print…") {
            document.printTrigger += 1
          }
          .disabled(document.fileURL == nil)

          Divider()

          Menu("Open Sample") {
            Button("Showcase (MD + Mermaid + UML)") { document.openSample(named: "showcase.md") }
            Button("Interactive Page (HTML)") { document.openSample(named: "sample.html") }
            Button("Architecture Graph (Mermaid)") { document.openSample(named: "architecture.mmd") }
            Button("Class & Sequence (PlantUML)") { document.openSample(named: "sequence-and-class.puml") }
          }
        } label: {
          Image(systemName: "ellipsis.circle")
        }
        .help("More Actions")
      }
    }
    .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
      handleDrop(providers: providers)
    }
    .onChange(of: effectiveIsDark, initial: true) { _, newValue in
      document.updateEffectiveAppearance(isDark: newValue)
    }
    .onChange(of: appState.pendingOpenURLs, initial: true) { _, _ in
      guard document.fileURL == nil || controlActiveState == .key else { return }
      while let next = appState.consumePendingURL() {
        document.open(url: next, isDarkMode: effectiveIsDark)
      }
    }
  }

  private func handleDrop(providers: [NSItemProvider]) -> Bool {
    guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
      return false
    }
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
        document.open(url: url, isDarkMode: effectiveIsDark)
      }
    }
    return true
  }
}
