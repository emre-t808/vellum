import AppKit
import Combine
import Foundation
import Observation
import Sparkle

@Observable
@MainActor
final class UpdateController {
  static let shared = UpdateController()
  static let releasesURL = URL(string: "https://github.com/emre-t808/vellum/releases")!

  let isConfigured: Bool
  private(set) var canCheckForUpdates: Bool

  var automaticallyChecksForUpdates: Bool {
    didSet {
      guard isConfigured else { return }
      controller.updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates
    }
  }

  private let controller: SPUStandardUpdaterController
  private var cancellables: Set<AnyCancellable> = []

  static func isValidConfiguration(publicKey: String?, feedURLString: String?) -> Bool {
    let trimmedKey = (publicKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedKey.isEmpty, !trimmedKey.hasPrefix("REPLACE_") else {
      return false
    }

    let trimmedFeed = (feedURLString ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    guard let url = URL(string: trimmedFeed),
      url.scheme?.lowercased() == "https",
      let host = url.host,
      !host.isEmpty
    else {
      return false
    }

    return true
  }

  private init() {
    let info = Bundle.main.infoDictionary
    let publicKey = info?["SUPublicEDKey"] as? String
    let feedURLString = info?["SUFeedURL"] as? String

    let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    let configured = Self.isValidConfiguration(publicKey: publicKey, feedURLString: feedURLString)
    let shouldStart = configured && !isRunningTests

    self.isConfigured = configured
    self.canCheckForUpdates = !isRunningTests
    self.automaticallyChecksForUpdates = false

    self.controller = SPUStandardUpdaterController(
      startingUpdater: shouldStart,
      updaterDelegate: nil,
      userDriverDelegate: nil
    )

    if shouldStart {
      self.automaticallyChecksForUpdates = controller.updater.automaticallyChecksForUpdates
      controller.updater.publisher(for: \.canCheckForUpdates)
        .sink { [weak self] value in
          Task { @MainActor [weak self] in
            self?.canCheckForUpdates = value
          }
        }
        .store(in: &cancellables)
    } else if configured {
      self.automaticallyChecksForUpdates = controller.updater.automaticallyChecksForUpdates
    }
  }

  func checkForUpdates() {
    if isConfigured {
      controller.checkForUpdates(nil)
      return
    }

    let alert = NSAlert()
    alert.alertStyle = .informational
    alert.messageText = "Automatic Updates Not Configured"
    alert.informativeText =
      "This build does not include a Sparkle public signing key. Official builds from GitHub Releases support automatic in-app updates."
    alert.addButton(withTitle: "Open Releases Page")
    alert.addButton(withTitle: "OK")

    if alert.runModal() == .alertFirstButtonReturn {
      NSWorkspace.shared.open(Self.releasesURL)
    }
  }
}
