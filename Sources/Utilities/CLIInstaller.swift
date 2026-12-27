import AppKit
import Foundation

enum CLIInstaller {
  static func installCLI() -> (success: Bool, message: String) {
    let fm = FileManager.default
    let bundledCLI = Bundle.main.bundleURL
      .appendingPathComponent("Contents/MacOS/vellum-cli")

    guard fm.isExecutableFile(atPath: bundledCLI.path) else {
      return (false, "Bundled vellum-cli binary was not found inside Vellum.app.")
    }

    let targets = [
      "/usr/local/bin/vellum",
      fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/vellum").path,
    ]

    for target in targets {
      let parent = (target as NSString).deletingLastPathComponent
      do {
        if !fm.fileExists(atPath: parent) {
          try fm.createDirectory(atPath: parent, withIntermediateDirectories: true)
        }
        if fm.fileExists(atPath: target) {
          try fm.removeItem(atPath: target)
        }
        try fm.createSymbolicLink(atPath: target, withDestinationPath: bundledCLI.path)
        return (true, "Installed `vellum` CLI at \(target)")
      } catch {
        continue
      }
    }

    return (false, "Could not create symlink in /usr/local/bin or ~/.local/bin.")
  }
}
