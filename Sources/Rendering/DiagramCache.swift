import CryptoKit
import Foundation

struct DiagramRenderResult: Sendable {
  let svg: String?
  let errorMessage: String?
  let source: String
  let fromCache: Bool
}

enum DiagramCache {
  static var cacheDirectory: URL {
    let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSTemporaryDirectory())
    return base
      .appendingPathComponent("com.happiness.vellum", isDirectory: true)
      .appendingPathComponent("diagram-cache", isDirectory: true)
  }

  static func hashKey(engine: String, isDarkMode: Bool, source: String) -> String {
    let payload = "\(engine)|\(isDarkMode ? "dark" : "light")|\(source)"
    let digest = SHA256.hash(data: Data(payload.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  static func readSVG(forKey key: String) -> String? {
    let fileURL = cacheDirectory.appendingPathComponent("\(key).svg")
    guard let data = try? Data(contentsOf: fileURL),
      let svg = String(data: data, encoding: .utf8),
      svg.contains("<svg")
    else {
      return nil
    }
    return svg
  }

  static func writeSVG(_ svg: String, forKey key: String) {
    let dir = cacheDirectory
    let fm = FileManager.default
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let fileURL = dir.appendingPathComponent("\(key).svg")
    try? Data(svg.utf8).write(to: fileURL, options: .atomic)
  }

  static func clearDiskCache() {
    let dir = cacheDirectory
    try? FileManager.default.removeItem(at: dir)
  }

  static func extractSVG(from text: String) -> String? {
    guard let start = text.range(of: "<svg"),
      let end = text.range(of: "</svg>", options: .backwards),
      start.lowerBound < end.upperBound
    else {
      return nil
    }
    return String(text[start.lowerBound..<end.upperBound])
  }
}
