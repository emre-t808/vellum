import AppKit
import Foundation
import Observation

enum AppTheme: String, CaseIterable, Sendable, Identifiable {
  case system
  case light
  case dark

  var id: String { rawValue }

  var label: String {
    switch self {
    case .system: "System"
    case .light: "Light"
    case .dark: "Dark"
    }
  }

  var symbolName: String {
    switch self {
    case .system: "circle.lefthalf.filled"
    case .light: "sun.max"
    case .dark: "moon"
    }
  }

  var next: AppTheme {
    switch self {
    case .system: .light
    case .light: .dark
    case .dark: .system
    }
  }

  var colorScheme: NSAppearance.Name? {
    switch self {
    case .system: nil
    case .light: .aqua
    case .dark: .darkAqua
    }
  }

  func resolveIsDark(systemIsDark: Bool) -> Bool {
    switch self {
    case .system: systemIsDark
    case .light: false
    case .dark: true
    }
  }
}

@Observable
@MainActor
final class AppState {
  static let shared = AppState()

  private static let themeKey = "vellum.theme"
  private static let recentsKey = "vellum.recentFiles"
  private static let maxRecents = 8

  var theme: AppTheme {
    didSet {
      UserDefaults.standard.set(theme.rawValue, forKey: Self.themeKey)
      applyWindowAppearance()
    }
  }

  var recentFileURLs: [URL] = []
  var pendingOpenURLs: [URL] = []

  private init() {
    if let savedTheme = UserDefaults.standard.string(forKey: Self.themeKey),
      let parsed = AppTheme(rawValue: savedTheme)
    {
      self.theme = parsed
    } else {
      self.theme = .system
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
    pendingOpenURLs.append(contentsOf: urls)
  }

  func consumePendingURL() -> URL? {
    guard !pendingOpenURLs.isEmpty else { return nil }
    return pendingOpenURLs.removeFirst()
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
