import Foundation

enum RuntimeLocator {
  static func findJavaExecutable() -> URL? {
    let fm = FileManager.default

    if let homePath = runAndTrim("/usr/libexec/java_home") {
      let candidate = URL(fileURLWithPath: homePath).appendingPathComponent("bin/java")
      if fm.isExecutableFile(atPath: candidate.path) {
        return candidate
      }
    }

    let fixedPaths = [
      "/opt/homebrew/opt/openjdk/bin/java",
      "/usr/local/opt/openjdk/bin/java",
    ]
    for path in fixedPaths where fm.isExecutableFile(atPath: path) {
      return URL(fileURLWithPath: path)
    }

    let jvmRoots = [
      "/Library/Java/JavaVirtualMachines",
      "/opt/homebrew/Cellar/openjdk",
    ]
    for root in jvmRoots {
      guard let children = try? fm.contentsOfDirectory(atPath: root) else { continue }
      for child in children.sorted().reversed() {
        let macPath = "\(root)/\(child)/Contents/Home/bin/java"
        if fm.isExecutableFile(atPath: macPath) {
          return URL(fileURLWithPath: macPath)
        }
        let cellarPath = "\(root)/\(child)/bin/java"
        if fm.isExecutableFile(atPath: cellarPath) {
          return URL(fileURLWithPath: cellarPath)
        }
      }
    }

    return nil
  }

  static func findPlantUMLJar() -> URL? {
    let fm = FileManager.default

    if let bundled = Bundle.main.url(forResource: "plantuml", withExtension: "jar", subdirectory: "Vendor"),
      fm.fileExists(atPath: bundled.path)
    {
      return bundled
    }

    let optDirs = [
      "/opt/homebrew/opt/plantuml/libexec",
      "/usr/local/opt/plantuml/libexec",
    ]
    for dir in optDirs {
      guard let files = try? fm.contentsOfDirectory(atPath: dir) else { continue }
      if let jar = files.sorted().first(where: { $0.hasPrefix("plantuml") && $0.hasSuffix(".jar") }) {
        return URL(fileURLWithPath: dir).appendingPathComponent(jar)
      }
    }

    return nil
  }

  static func findGraphvizDot() -> URL? {
    let fm = FileManager.default
    let candidates = [
      "/opt/homebrew/bin/dot",
      "/usr/local/bin/dot",
      "/usr/bin/dot",
    ]
    for path in candidates where fm.isExecutableFile(atPath: path) {
      return URL(fileURLWithPath: path)
    }
    return nil
  }

  static func findD2Executable() -> URL? {
    let fm = FileManager.default
    let home = fm.homeDirectoryForCurrentUser.path
    let candidates = [
      "/opt/homebrew/bin/d2",
      "/usr/local/bin/d2",
      "\(home)/.local/bin/d2",
      "/usr/bin/d2",
    ]
    for path in candidates where fm.isExecutableFile(atPath: path) {
      return URL(fileURLWithPath: path)
    }
    return nil
  }

  private static func runAndTrim(_ executable: String) -> String? {
    guard FileManager.default.isExecutableFile(atPath: executable) else { return nil }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    let outPipe = Pipe()
    process.standardOutput = outPipe
    process.standardError = Pipe()
    do {
      try process.run()
      process.waitUntilExit()
      guard process.terminationStatus == 0 else { return nil }
      let data = outPipe.fileHandleForReading.readDataToEndOfFile()
      let value = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
      return (value?.isEmpty == false) ? value : nil
    } catch {
      return nil
    }
  }
}
