import Foundation

actor GraphvizRenderer {
  static let shared = GraphvizRenderer()

  private var cache: [String: String] = [:]

  func clearCache() {
    cache.removeAll()
  }

  func render(source: String, isDarkMode: Bool) async -> DiagramRenderResult {
    let key = DiagramCache.hashKey(engine: "graphviz", isDarkMode: isDarkMode, source: source)
    if let svg = cache[key] {
      return DiagramRenderResult(svg: svg, errorMessage: nil, source: source, fromCache: true)
    }
    if let diskSVG = DiagramCache.readSVG(forKey: key) {
      cache[key] = diskSVG
      return DiagramRenderResult(svg: diskSVG, errorMessage: nil, source: source, fromCache: true)
    }

    guard let dotURL = RuntimeLocator.findGraphvizDot() else {
      return DiagramRenderResult(
        svg: nil,
        errorMessage: "Graphviz `dot` not found. Install Graphviz (`brew install graphviz`) to render DOT diagrams.",
        source: source,
        fromCache: false
      )
    }

    let result = await withCheckedContinuation { continuation in
      DispatchQueue.global(qos: .userInitiated).async {
        continuation.resume(returning: Self.runDotSync(dotURL: dotURL, source: source, isDarkMode: isDarkMode))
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
    maxConcurrency: Int = 4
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

  private static func runDotSync(dotURL: URL, source: String, isDarkMode: Bool) -> DiagramRenderResult {
    let process = Process()
    process.executableURL = dotURL
    var args = ["-Tsvg", "-Gbgcolor=transparent"]
    if isDarkMode {
      args.append(contentsOf: [
        "-Gfontcolor=#ececef",
        "-Ncolor=#6e6e78",
        "-Nfontcolor=#ececef",
        "-Nfillcolor=#222226",
        "-Nstyle=filled",
        "-Ecolor=#8e8e98",
        "-Efontcolor=#d1d1d6",
      ])
    } else {
      args.append(contentsOf: [
        "-Nfontname=Helvetica",
        "-Efontname=Helvetica",
        "-Gfontname=Helvetica",
      ])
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
      return DiagramRenderResult(
        svg: nil,
        errorMessage: "Failed to launch Graphviz: \(error.localizedDescription)",
        source: source,
        fromCache: false
      )
    }

    let group = DispatchGroup()
    let outputBox = GraphvizDataBox()
    let errorBox = GraphvizDataBox()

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
      errorMessage: stderrText.isEmpty ? "Graphviz exited with status \(process.terminationStatus)." : stderrText,
      source: source,
      fromCache: false
    )
  }
}

private final class GraphvizDataBox: @unchecked Sendable {
  var data = Data()
}
