import CryptoKit
import Foundation

struct PlantUMLRenderResult: Sendable {
  let svg: String?
  let errorMessage: String?
  let source: String
  let fromCache: Bool
}

actor PlantUMLRenderer {
  static let shared = PlantUMLRenderer()

  private var cache: [String: PlantUMLRenderResult] = [:]

  func clearCache() {
    cache.removeAll()
  }

  func render(source: String, isDarkMode: Bool) async -> PlantUMLRenderResult {
    let dotURL = RuntimeLocator.findGraphvizDot()
    let normalized = PlantUMLNormalizer.normalize(source, useSmetana: dotURL == nil)
    let cacheKey = Self.hashKey(normalized: normalized, isDarkMode: isDarkMode)

    if let cached = cache[cacheKey] {
      return PlantUMLRenderResult(
        svg: cached.svg,
        errorMessage: cached.errorMessage,
        source: source,
        fromCache: true
      )
    }

    guard let javaURL = RuntimeLocator.findJavaExecutable() else {
      return PlantUMLRenderResult(
        svg: nil,
        errorMessage: "Java runtime not found. Install OpenJDK (`brew install openjdk`) to render UML diagrams.",
        source: source,
        fromCache: false
      )
    }

    guard let jarURL = RuntimeLocator.findPlantUMLJar() else {
      return PlantUMLRenderResult(
        svg: nil,
        errorMessage: "plantuml.jar not found. Run `scripts/setup-vendor.sh` or `brew install plantuml`.",
        source: source,
        fromCache: false
      )
    }

    let result = await Self.executePlantUML(
      javaURL: javaURL,
      jarURL: jarURL,
      dotURL: dotURL,
      normalizedSource: normalized,
      originalSource: source,
      isDarkMode: isDarkMode
    )

    if result.svg != nil {
      cache[cacheKey] = result
    }
    return result
  }

  func renderBatch(
    _ blocks: [EmbeddedUMLBlock],
    isDarkMode: Bool,
    maxConcurrency: Int = 4
  ) async -> [String: PlantUMLRenderResult] {
    guard !blocks.isEmpty else { return [:] }

    var results: [String: PlantUMLRenderResult] = [:]
    var iterator = blocks.makeIterator()

    await withTaskGroup(of: (String, PlantUMLRenderResult).self) { group in
      for _ in 0..<min(maxConcurrency, blocks.count) {
        if let block = iterator.next() {
          group.addTask {
            let rendered = await self.render(source: block.source, isDarkMode: isDarkMode)
            return (block.id, rendered)
          }
        }
      }

      while let (id, rendered) = await group.next() {
        results[id] = rendered
        if let nextBlock = iterator.next() {
          group.addTask {
            let nextRendered = await self.render(source: nextBlock.source, isDarkMode: isDarkMode)
            return (nextBlock.id, nextRendered)
          }
        }
      }
    }

    return results
  }

  private static func hashKey(normalized: String, isDarkMode: Bool) -> String {
    let payload = "\(isDarkMode ? "dark" : "light")|\(normalized)"
    let digest = SHA256.hash(data: Data(payload.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  private static func executePlantUML(
    javaURL: URL,
    jarURL: URL,
    dotURL: URL?,
    normalizedSource: String,
    originalSource: String,
    isDarkMode: Bool
  ) async -> PlantUMLRenderResult {
    await withCheckedContinuation { continuation in
      DispatchQueue.global(qos: .userInitiated).async {
        let result = runPlantUMLSync(
          javaURL: javaURL,
          jarURL: jarURL,
          dotURL: dotURL,
          normalizedSource: normalizedSource,
          originalSource: originalSource,
          isDarkMode: isDarkMode
        )
        continuation.resume(returning: result)
      }
    }
  }

  private static func runPlantUMLSync(
    javaURL: URL,
    jarURL: URL,
    dotURL: URL?,
    normalizedSource: String,
    originalSource: String,
    isDarkMode: Bool
  ) -> PlantUMLRenderResult {
    let process = Process()
    process.executableURL = javaURL

    var args = [
      "-Djava.awt.headless=true",
      "-jar", jarURL.path,
      "-tsvg",
      "-pipe",
      "-charset", "UTF-8",
    ]
    if isDarkMode {
      args.append("-darkmode")
    }
    if let dotURL {
      args.append(contentsOf: ["-graphvizdot", dotURL.path])
    }
    process.arguments = args

    let stdinPipe = Pipe()
    let stdoutPipe = Pipe()
    let stderrPipe = Pipe()
    process.standardInput = stdinPipe
    process.standardOutput = stdoutPipe
    process.standardError = stderrPipe

    do {
      try process.run()
    } catch {
      return PlantUMLRenderResult(
        svg: nil,
        errorMessage: "Failed to launch PlantUML: \(error.localizedDescription)",
        source: originalSource,
        fromCache: false
      )
    }

    let group = DispatchGroup()
    let outputBox = DataBox()
    let errorBox = DataBox()

    group.enter()
    DispatchQueue.global(qos: .userInitiated).async {
      outputBox.data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
      group.leave()
    }

    group.enter()
    DispatchQueue.global(qos: .userInitiated).async {
      errorBox.data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
      group.leave()
    }

    if let inputData = normalizedSource.data(using: .utf8) {
      stdinPipe.fileHandleForWriting.write(inputData)
    }
    try? stdinPipe.fileHandleForWriting.close()

    process.waitUntilExit()
    group.wait()

    let stdoutText = String(data: outputBox.data, encoding: .utf8) ?? ""
    let stderrText = String(data: errorBox.data, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

    if process.terminationStatus == 0, let svg = extractSVG(from: stdoutText) {
      return PlantUMLRenderResult(svg: svg, errorMessage: nil, source: originalSource, fromCache: false)
    }

    let message: String
    if !stderrText.isEmpty {
      message = stderrText
    } else if let svgError = extractSVGErrorMessage(from: stdoutText) {
      message = svgError
    } else {
      message = "PlantUML exited with status \(process.terminationStatus)."
    }

    return PlantUMLRenderResult(svg: nil, errorMessage: message, source: originalSource, fromCache: false)
  }

  private static func extractSVG(from text: String) -> String? {
    guard let start = text.range(of: "<svg"),
      let end = text.range(of: "</svg>", options: .backwards),
      start.lowerBound < end.upperBound
    else {
      return nil
    }
    return String(text[start.lowerBound..<end.upperBound])
  }

  private static func extractSVGErrorMessage(from text: String) -> String? {
    guard text.contains("<svg") else { return nil }
    let pattern = #"<text[^>]*>([^<]+)</text>"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let range = NSRange(text.startIndex..., in: text)
    let lines = regex.matches(in: text, range: range).compactMap { match -> String? in
      guard let capture = Range(match.range(at: 1), in: text) else { return nil }
      return String(text[capture])
        .replacingOccurrences(of: "&lt;", with: "<")
        .replacingOccurrences(of: "&gt;", with: ">")
        .replacingOccurrences(of: "&amp;", with: "&")
        .trimmingCharacters(in: .whitespaces)
    }.filter { !$0.isEmpty }
    return lines.isEmpty ? nil : lines.joined(separator: "\n")
  }
}

private final class DataBox: @unchecked Sendable {
  var data = Data()
}
