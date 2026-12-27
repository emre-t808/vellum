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
      .frame(minWidth: 640, minHeight: 460)
      .focusedSceneValue(\.activeDocument, document)
  }
}

struct VellumCommands: Commands {
  @FocusedValue(\.activeDocument) private var activeDocument
  @Bindable var appState: AppState

  var body: some Commands {
    CommandGroup(replacing: .newItem) {
      Button("Open File…") {
        activeDocument?.presentOpenPanel()
      }
      .keyboardShortcut("o", modifiers: .command)
      .disabled(activeDocument == nil)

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
        Button("Showcase (MD + Mermaid + UML)") { activeDocument?.openSample(named: "showcase.md") }
        Button("Interactive Page (HTML)") { activeDocument?.openSample(named: "sample.html") }
        Button("Architecture Graph (Mermaid)") { activeDocument?.openSample(named: "architecture.mmd") }
        Button("Class & Sequence (PlantUML)") { activeDocument?.openSample(named: "sequence-and-class.puml") }
      }
      .disabled(activeDocument == nil)

      Divider()

      Button("Reload") {
        activeDocument?.reload(preserveScroll: true)
      }
      .keyboardShortcut("r", modifiers: .command)
      .disabled(activeDocument?.fileURL == nil)

      Divider()

      Button("Export PDF…") {
        activeDocument?.exportPDFTrigger += 1
      }
      .keyboardShortcut("e", modifiers: .command)
      .disabled(activeDocument?.fileURL == nil)

      Button("Print…") {
        activeDocument?.printTrigger += 1
      }
      .keyboardShortcut("p", modifiers: .command)
      .disabled(activeDocument?.fileURL == nil)
    }

    CommandGroup(after: .textEditing) {
      Button("Find…") {
        activeDocument?.showFindBar = true
      }
      .keyboardShortcut("f", modifiers: .command)
      .disabled(activeDocument?.fileURL == nil || activeDocument?.showSource == true)
    }

    CommandMenu("View") {
      Button("Toggle Outline") {
        activeDocument?.showOutline.toggle()
      }
      .keyboardShortcut("o", modifiers: [.command, .shift])
      .disabled(activeDocument?.kind != .markdown || (activeDocument?.tocItems.isEmpty ?? true))

      Button("Toggle Source") {
        activeDocument?.showSource.toggle()
      }
      .keyboardShortcut("s", modifiers: [.command, .shift])
      .disabled(activeDocument?.fileURL == nil)

      Divider()

      Button("Cycle Theme (\(appState.theme.label))") {
        appState.theme = appState.theme.next
      }
      .keyboardShortcut("t", modifiers: [.command, .shift])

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
    }
  }
}

@main
struct VellumApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  @State private var appState = AppState.shared

  var body: some Scene {
    WindowGroup {
      DocumentWindowView(appState: appState)
    }
    .defaultSize(width: 980, height: 740)
    .windowToolbarStyle(.unifiedCompact(showsTitle: true))
    .commands {
      VellumCommands(appState: appState)
    }
  }
}
