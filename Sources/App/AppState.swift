import AppKit
import Foundation
import Observation

enum AppTheme: String, CaseIterable, Sendable, Identifiable {
  case system
  case light
  case paper
  case dark

  var id: String { rawValue }

  var label: String {
    switch self {
    case .system: "System"
    case .light: "Light"
    case .paper: "Paper"
    case .dark: "Dark"
    }
  }

  var symbolName: String {
    switch self {
    case .system: "circle.lefthalf.filled"
    case .light: "sun.max"
    case .paper: "book.closed"
    case .dark: "moon"
    }
  }

  var next: AppTheme {
    switch self {
    case .system: .light
    case .light: .paper
    case .paper: .dark
    case .dark: .system
    }
  }

  var colorScheme: NSAppearance.Name? {
    switch self {
    case .system: nil
    case .light, .paper: .aqua
    case .dark: .darkAqua
    }
  }

  func resolveIsDark(systemIsDark: Bool) -> Bool {
    switch self {
    case .system: systemIsDark
    case .light, .paper: false
    case .dark: true
    }
  }

  func webThemeName(systemIsDark: Bool) -> String {
    switch self {
    case .paper: "paper"
    case .light: "light"
    case .dark: "dark"
    case .system: systemIsDark ? "dark" : "light"
    }
  }
}

enum TypographyStyle: String, CaseIterable, Sendable, Identifiable {
  case sans
  case serif
  case mono
  case dyslexic

  var id: String { rawValue }

  var label: String {
    switch self {
    case .sans: "Technical Sans"
    case .serif: "Editorial Serif"
    case .mono: "Monospace"
    case .dyslexic: "Accessible (Dyslexic)"
    }
  }
}

enum PendingOpenItem: Equatable, Sendable {
  case file(URL)
  case folder(URL)
  case clipboard
}

@Observable
@MainActor
final class AppState {
  static let shared = AppState()

  private static let themeKey = "vellum.theme"
  private static let typographyKey = "vellum.typography"
  private static let hideCodeKey = "vellum.hideCodeBlocks"
  private static let menuBarKey = "vellum.showMenuBarExtra"
  private static let recentsKey = "vellum.recentFiles"
  private static let maxRecents = 10

  var theme: AppTheme {
    didSet {
      UserDefaults.standard.set(theme.rawValue, forKey: Self.themeKey)
      applyWindowAppearance()
    }
  }

  var typography: TypographyStyle {
    didSet {
      UserDefaults.standard.set(typography.rawValue, forKey: Self.typographyKey)
    }
  }

  var hideCodeBlocks: Bool {
    didSet {
      UserDefaults.standard.set(hideCodeBlocks, forKey: Self.hideCodeKey)
    }
  }

  var showMenuBarExtra: Bool {
    didSet {
      UserDefaults.standard.set(showMenuBarExtra, forKey: Self.menuBarKey)
    }
  }

  var recentFileURLs: [URL] = []
  var pendingOpenItems: [PendingOpenItem] = []

  var pendingOpenURLs: [URL] {
    get {
      pendingOpenItems.compactMap {
        if case .file(let url) = $0 { return url }
        return nil
      }
    }
    set {
      pendingOpenItems = newValue.map { .file($0) }
    }
  }

  private init() {
    if let savedTheme = UserDefaults.standard.string(forKey: Self.themeKey),
      let parsed = AppTheme(rawValue: savedTheme)
    {
      self.theme = parsed
    } else {
      self.theme = .system
    }

    if let savedTypo = UserDefaults.standard.string(forKey: Self.typographyKey),
      let parsed = TypographyStyle(rawValue: savedTypo)
    {
      self.typography = parsed
    } else {
      self.typography = .sans
    }

    self.hideCodeBlocks = UserDefaults.standard.bool(forKey: Self.hideCodeKey)
    if UserDefaults.standard.object(forKey: Self.menuBarKey) == nil {
      self.showMenuBarExtra = true
    } else {
      self.showMenuBarExtra = UserDefaults.standard.bool(forKey: Self.menuBarKey)
    }
    self.recentFileURLs = Self.loadRecents()
  }

  func recordRecent(_ url: URL) {
    let standardized = url.standardizedFileURL
    var updated = recentFileURLs.filter { $0.standardizedFileURL != standardized }
    updated.insert(standardized, at: 0)
    if updated.count > Self.maxRecents {
      updated = Array(updated.prefix(Self.maxRecents))
    }
    recentFileURLs = updated
    UserDefaults.standard.set(updated.map(\.path), forKey: Self.recentsKey)
  }

  func clearRecents() {
    recentFileURLs = []
    UserDefaults.standard.removeObject(forKey: Self.recentsKey)
  }

  func queueOpen(urls: [URL]) {
    let fm = FileManager.default
    for url in urls {
      if url.scheme?.lowercased() == "vellum" {
        handleVellumURL(url)
        continue
      }
      var isDir: ObjCBool = false
      let std = url.standardizedFileURL
      if fm.fileExists(atPath: std.path, isDirectory: &isDir), isDir.boolValue {
        pendingOpenItems.append(.folder(std))
      } else {
        pendingOpenItems.append(.file(std))
      }
    }
  }

  func queueClipboard() {
    pendingOpenItems.append(.clipboard)
  }

  func queueFolder(_ url: URL) {
    pendingOpenItems.append(.folder(url.standardizedFileURL))
  }

  func consumePendingItem() -> PendingOpenItem? {
    guard !pendingOpenItems.isEmpty else { return nil }
    return pendingOpenItems.removeFirst()
  }

  func consumePendingURL() -> URL? {
    guard let idx = pendingOpenItems.firstIndex(where: {
      if case .file = $0 { return true }
      return false
    }) else {
      return nil
    }
    if case .file(let url) = pendingOpenItems.remove(at: idx) {
      return url
    }
    return nil
  }

  func handleVellumURL(_ url: URL) {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
    let host = (components.host ?? "").lowercased()
    let queryItems = components.queryItems ?? []
    let pathValue = queryItems.first(where: { $0.name == "path" })?.value

    switch host {
    case "clipboard":
      queueClipboard()
    case "folder":
      if let pathValue, !pathValue.isEmpty {
        let expanded = (pathValue as NSString).expandingTildeInPath
        queueFolder(URL(fileURLWithPath: expanded))
      }
    case "open":
      if let pathValue, !pathValue.isEmpty {
        let expanded = (pathValue as NSString).expandingTildeInPath
        let fileURL = URL(fileURLWithPath: expanded).standardizedFileURL
        queueOpen(urls: [fileURL])
      }
    default:
      break
    }
  }

  func applyWindowAppearance() {
    let appearance = theme.colorScheme.flatMap { NSAppearance(named: $0) }
    NSApp.appearance = appearance
  }

  private static func loadRecents() -> [URL] {
    guard let paths = UserDefaults.standard.stringArray(forKey: recentsKey) else { return [] }
    let fm = FileManager.default
    return paths
      .map { URL(fileURLWithPath: $0).standardizedFileURL }
      .filter { fm.fileExists(atPath: $0.path) }
  }
}
