import AppKit
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    AppState.shared.applyWindowAppearance()

    // Support launching directly from terminal with a file argument.
    let args = Array(CommandLine.arguments.dropFirst())
    let fileURLs = args.compactMap { arg -> URL? in
      guard !arg.hasPrefix("-") else { return nil }
      let expanded = (arg as NSString).expandingTildeInPath
      let url = URL(fileURLWithPath: expanded).standardizedFileURL
      return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    if !fileURLs.isEmpty {
      AppState.shared.queueOpen(urls: fileURLs)
    }
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    AppState.shared.queueOpen(urls: urls)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    true
  }
}
