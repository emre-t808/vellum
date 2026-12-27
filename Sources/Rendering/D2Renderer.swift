import Foundation

actor D2Renderer {
  static let shared = D2Renderer()

  private var cache: [String: String] = [:]

  func clearCache() {
    cache.removeAll()
  }

  func render(source: String, isDarkMode: Bool) async -> DiagramRenderResult {
    let key = DiagramCache.hashKey(engine: "d2", isDarkMode: isDarkMode, source: source)
    if let svg = cache[key] {
      return DiagramRenderResult(svg: svg, errorMessage: nil, source: source, fromCache: true)
    }
    if let diskSVG = DiagramCache.readSVG(forKey: key) {
      cache[key] = diskSVG
      return DiagramRenderResult(svg: diskSVG, errorMessage: nil, source: source, fromCache: true)
    }

    guard let d2URL = RuntimeLocator.findD2Executable() else {
      return DiagramRenderResult(
        svg: nil,
        errorMessage: "D2 CLI not found. Install D2 (`brew install d2`) to render D2 diagrams.",
        source: source,
        fromCache: false
      )
    }

    let result = await withCheckedContinuation { continuation in
      DispatchQueue.global(qos: .userInitiated).async {
        continuation.resume(returning: Self.runD2Sync(d2URL: d2URL, source: source, isDarkMode: isDarkMode))
      }
    }

    if let svg = result.svg {
      cache[key] = svg
      DiagramCache.writeSVG(svg, forKey: key)
    }
    return result
  }

  func renderBatch(
    _ blocks: [EmbeddedUMLBlock],
    isDarkMode: Bool,
    maxConcurrency: Int = 3
  ) async -> [String: DiagramRenderResult] {
    guard !blocks.isEmpty else { return [:] }
    var results: [String: DiagramRenderResult] = [:]
    var iterator = blocks.makeIterator()

    await withTaskGroup(of: (String, DiagramRenderResult).self) { group in
      for _ in 0..<min(maxConcurrency, blocks.count) {
        if let block = iterator.next() {
          group.addTask {
            (block.id, await self.render(source: block.source, isDarkMode: isDarkMode))
          }
        }
      }
      while let (id, res) = await group.next() {
        results[id] = res
        if let next = iterator.next() {
          group.addTask {
            (next.id, await self.render(source: next.source, isDarkMode: isDarkMode))
          }
        }
      }
    }
    return results
  }

  private static func runD2Sync(d2URL: URL, source: String, isDarkMode: Bool) -> DiagramRenderResult {
    let process = Process()
    process.executableURL = d2URL
    process.arguments = [
      "--theme", isDarkMode ? "200" : "0",
      "-",
      "-",
    ]

    let stdinPipe = Pipe()
    let stdoutPipe = Pipe()
    let stderrPipe = Pipe()
    process.standardInput = stdinPipe
    process.standardOutput = stdoutPipe
    process.standardError = stderrPipe

    do {
      try process.run()
    } catch {
      return DiagramRenderResult(
        svg: nil,
        errorMessage: "Failed to launch D2: \(error.localizedDescription)",
        source: source,
        fromCache: false
      )
    }

    let group = DispatchGroup()
    let outputBox = D2DataBox()
    let errorBox = D2DataBox()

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

    if let inputData = source.data(using: .utf8) {
      stdinPipe.fileHandleForWriting.write(inputData)
    }
    try? stdinPipe.fileHandleForWriting.close()

    process.waitUntilExit()
    group.wait()

    let stdoutText = String(data: outputBox.data, encoding: .utf8) ?? ""
    let stderrText = String(data: errorBox.data, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

    if process.terminationStatus == 0, let svg = DiagramCache.extractSVG(from: stdoutText) {
      return DiagramRenderResult(svg: svg, errorMessage: nil, source: source, fromCache: false)
    }

    return DiagramRenderResult(
      svg: nil,
      errorMessage: stderrText.isEmpty ? "D2 exited with status \(process.terminationStatus)." : stderrText,
      source: source,
      fromCache: false
    )
  }
}

private final class D2DataBox: @unchecked Sendable {
  var data = Data()
}
