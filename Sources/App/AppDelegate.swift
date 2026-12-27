import AppKit
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSWindow.allowsAutomaticWindowTabbing = true
    AppState.shared.applyWindowAppearance()

    // Support launching directly from terminal with file/folder arguments.
    let args = Array(CommandLine.arguments.dropFirst())
    var urls: [URL] = []
    for arg in args {
      if arg == "--clipboard" {
        AppState.shared.queueClipboard()
        continue
      }
      guard !arg.hasPrefix("-") else { continue }
      let expanded = (arg as NSString).expandingTildeInPath
      let url = URL(fileURLWithPath: expanded).standardizedFileURL
      if FileManager.default.fileExists(atPath: url.path) {
        urls.append(url)
      }
    }
    if !urls.isEmpty {
      AppState.shared.queueOpen(urls: urls)
    }
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    AppState.shared.queueOpen(urls: urls)
    NSApp.activate(ignoringOtherApps: true)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }
}
