import SwiftUI

struct FocusedDocumentKey: FocusedValueKey {
  typealias Value = DocumentModel
}

extension FocusedValues {
  var activeDocument: DocumentModel? {
    get { self[FocusedDocumentKey.self] }
    set { self[FocusedDocumentKey.self] = newValue }
  }
}

struct DocumentWindowView: View {
  @State private var document = DocumentModel()
  @Bindable var appState: AppState

  var body: some View {
    ContentView(document: document, appState: appState)
      .frame(minWidth: 680, minHeight: 480)
      .focusedSceneValue(\.activeDocument, document)
  }
}

struct VellumCommands: Commands {
  @FocusedValue(\.activeDocument) private var activeDocument
  @Bindable var appState: AppState
  @Bindable var updateController: UpdateController
  @Environment(\.openWindow) private var openWindow

  var body: some Commands {
    CommandGroup(after: .appInfo) {
      Button("Check for Updates…") {
        updateController.checkForUpdates()
      }
      .disabled(!updateController.canCheckForUpdates)

      Toggle("Automatically Check for Updates", isOn: $updateController.automaticallyChecksForUpdates)
        .disabled(!updateController.isConfigured)
    }

    CommandGroup(replacing: .newItem) {
      Button("New Window") {
        openWindow(id: "document")
      }
      .keyboardShortcut("n", modifiers: .command)

      Button("Open File or Folder…") {
        activeDocument?.presentOpenPanel()
      }
      .keyboardShortcut("o", modifiers: .command)
      .disabled(activeDocument == nil)

      Button("Render Clipboard") {
        if let doc = activeDocument {
          doc.openClipboard()
        } else {
          appState.queueClipboard()
          openWindow(id: "document")
        }
      }
      .keyboardShortcut("v", modifiers: [.command, .shift])

      Menu("Open Recent") {
        if appState.recentFileURLs.isEmpty {
          Text("No Recent Files")
        } else {
          ForEach(appState.recentFileURLs, id: \.self) { url in
            Button(url.lastPathComponent) {
              activeDocument?.open(url: url)
            }
          }
          Divider()
          Button("Clear Recents") {
            appState.clearRecents()
          }
        }
      }
      .disabled(activeDocument == nil)

      Menu("Open Sample") {
        Button("Showcase (MD + Math + Mermaid + UML + DOT)") { activeDocument?.openSample(named: "showcase.md") }
        Button("Interactive Page (HTML)") { activeDocument?.openSample(named: "sample.html") }
        Button("Architecture Graph (Mermaid)") { activeDocument?.openSample(named: "architecture.mmd") }
        Button("Class & Sequence (PlantUML)") { activeDocument?.openSample(named: "sequence-and-class.puml") }
        Button("Jupyter Notebook (.ipynb)") { activeDocument?.openSample(named: "notebook.ipynb") }
        Button("AI Eval Trace (.jsonl)") { activeDocument?.openSample(named: "eval-trace.jsonl") }
        Button("Metrics Table (.csv)") { activeDocument?.openSample(named: "metrics.csv") }
        Button("Code Patch (.diff)") { activeDocument?.openSample(named: "changes.diff") }
        Button("Graphviz (.dot)") { activeDocument?.openSample(named: "graph.dot") }
        Button("Vega-Lite Chart (.vl.json)") { activeDocument?.openSample(named: "chart.vl.json") }
      }
      .disabled(activeDocument == nil)

      Divider()

      Button("Reload") {
        activeDocument?.reload(preserveScroll: true)
      }
      .keyboardShortcut("r", modifiers: .command)
      .disabled(activeDocument?.fileURL == nil)

      Divider()

      Button("Copy Rich Text (with PNG Diagrams)") {
        activeDocument?.copyRichTextTrigger += 1
      }
      .keyboardShortcut("c", modifiers: [.command, .shift])
      .disabled(activeDocument?.hasDocument != true)

      Button("Export PDF…") {
        activeDocument?.exportPDFTrigger += 1
      }
      .keyboardShortcut("e", modifiers: .command)
      .disabled(activeDocument?.hasDocument != true)

      Button("Export Portable HTML…") {
        activeDocument?.exportPortableHTMLTrigger += 1
      }
      .keyboardShortcut("e", modifiers: [.command, .shift])
      .disabled(activeDocument?.hasDocument != true)

      Button("Batch Export Folder…") {
        activeDocument?.presentBatchExport()
      }
      .disabled(activeDocument?.currentDirectoryURL == nil)

      Button("Print…") {
        activeDocument?.printTrigger += 1
      }
      .keyboardShortcut("p", modifiers: .command)
      .disabled(activeDocument?.hasDocument != true)

      Divider()

      Button("Install 'vellum' CLI…") {
        let result = CLIInstaller.installCLI()
        if let doc = activeDocument {
          if result.success { doc.showToast(result.message) }
          else { doc.errorMessage = result.message }
        }
      }
    }

    CommandGroup(after: .textEditing) {
      Button("Find…") {
        activeDocument?.showFindBar = true
      }
      .keyboardShortcut("f", modifiers: .command)
      .disabled(activeDocument?.hasDocument != true || activeDocument?.showSource == true)
    }

    CommandMenu("Navigate") {
      Button("Back") {
        activeDocument?.goBack()
      }
      .keyboardShortcut("[", modifiers: .command)
      .disabled(activeDocument?.canGoBack != true)

      Button("Forward") {
        activeDocument?.goForward()
      }
      .keyboardShortcut("]", modifiers: .command)
      .disabled(activeDocument?.canGoForward != true)

      Divider()

      Button("Previous File in Folder") {
        activeDocument?.openPreviousSibling()
      }
      .keyboardShortcut(.leftArrow, modifiers: .option)
      .disabled((activeDocument?.siblingCount ?? 0) <= 1)

      Button("Next File in Folder") {
        activeDocument?.openNextSibling()
      }
      .keyboardShortcut(.rightArrow, modifiers: .option)
      .disabled((activeDocument?.siblingCount ?? 0) <= 1)

      Button("Folder Contact Sheet") {
        activeDocument?.showContactSheet.toggle()
      }
      .keyboardShortcut("g", modifiers: .command)
      .disabled(activeDocument?.currentDirectoryURL == nil)
    }

    CommandMenu("View") {
      Button("Toggle Outline") {
        activeDocument?.showOutline.toggle()
      }
      .keyboardShortcut("o", modifiers: [.command, .shift])
      .disabled(activeDocument?.tocItems.isEmpty ?? true)

      Button("Toggle Source") {
        activeDocument?.showSource.toggle()
      }
      .keyboardShortcut("s", modifiers: [.command, .shift])
      .disabled(activeDocument?.hasDocument != true)

      Button("Presentation Mode") {
        activeDocument?.isPresentationMode.toggle()
      }
      .keyboardShortcut("p", modifiers: [.command, .shift])
      .disabled(activeDocument?.kind != .markdown)

      Button("Study / Recall Mode") {
        activeDocument?.isStudyMode.toggle()
      }
      .keyboardShortcut("l", modifiers: [.command, .shift])
      .disabled(activeDocument?.kind != .markdown)

      Button("Read Aloud / Stop") {
        activeDocument?.ttsRequestTrigger += 1
      }
      .disabled(activeDocument?.hasDocument != true || activeDocument?.kind?.isDiagramStage == true)

      Divider()

      Button("Cycle Theme (\(appState.theme.label))") {
        appState.theme = appState.theme.next
      }
      .keyboardShortcut("t", modifiers: [.command, .shift])

      Menu("Theme") {
        ForEach(AppTheme.allCases) { theme in
          Button {
            appState.theme = theme
          } label: {
            if appState.theme == theme {
              Label(theme.label, systemImage: "checkmark")
            } else {
              Text(theme.label)
            }
          }
        }
      }

      Menu("Typography") {
        ForEach(TypographyStyle.allCases) { style in
          Button {
            appState.typography = style
          } label: {
            if appState.typography == style {
              Label(style.label, systemImage: "checkmark")
            } else {
              Text(style.label)
            }
          }
        }
      }

      Toggle("Hide Code Blocks", isOn: $appState.hideCodeBlocks)

      Button("Float Window on Top") {
        activeDocument?.isPinnedOnTop.toggle()
      }
      .disabled(activeDocument == nil)

      Divider()

      Button("Zoom In") {
        activeDocument?.zoomIn()
      }
      .keyboardShortcut("=", modifiers: .command)
      .disabled(activeDocument == nil)

      Button("Zoom Out") {
        activeDocument?.zoomOut()
      }
      .keyboardShortcut("-", modifiers: .command)
      .disabled(activeDocument == nil)

      Button("Actual Size / Fit") {
        activeDocument?.resetZoom()
      }
      .keyboardShortcut("0", modifiers: .command)
      .disabled(activeDocument == nil)

      Divider()

      Toggle("Show Menu Bar Helper", isOn: $appState.showMenuBarExtra)
    }
  }
}

@main
struct VellumApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  @State private var appState = AppState.shared
  @State private var updateController = UpdateController.shared
  @Environment(\.openWindow) private var openWindow

  private var isRunningTests: Bool {
    ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
  }

  var body: some Scene {
    WindowGroup(id: "document") {
      DocumentWindowView(appState: appState)
    }
    .defaultSize(width: 1020, height: 760)
    .windowToolbarStyle(.unifiedCompact(showsTitle: true))
    .commands {
      VellumCommands(appState: appState, updateController: updateController)
    }

    MenuBarExtra(
      "Vellum",
      systemImage: "doc.richtext",
      isInserted: isRunningTests ? .constant(false) : $appState.showMenuBarExtra
    ) {
      Button("Render Clipboard") {
        appState.queueClipboard()
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "document")
      }
      Button("New Window") {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "document")
      }
      if !appState.recentFileURLs.isEmpty {
        Divider()
        ForEach(appState.recentFileURLs.prefix(5), id: \.self) { url in
          Button(url.lastPathComponent) {
            appState.queueOpen(urls: [url])
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "document")
          }
        }
      }
      Divider()
      Button("Check for Updates…") {
        NSApp.activate(ignoringOtherApps: true)
        updateController.checkForUpdates()
      }
      .disabled(!updateController.canCheckForUpdates)
      Button("Quit Vellum") {
        NSApp.terminate(nil)
      }
    }
  }
}
