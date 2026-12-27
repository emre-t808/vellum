import Foundation

struct FrontmatterEntry: Identifiable, Hashable, Sendable {
  let id: String
  let key: String
  let value: String
}

struct EmbeddedUMLBlock: Identifiable, Hashable, Sendable {
  let id: String
  let source: String
  let language: String
}

typealias EmbeddedDiagramBlock = EmbeddedUMLBlock

struct PreprocessedMarkdown: Sendable {
  let frontmatter: [FrontmatterEntry]
  let markdownBody: String
  let umlBlocks: [EmbeddedUMLBlock]
  let dotBlocks: [EmbeddedUMLBlock]
  let d2Blocks: [EmbeddedUMLBlock]
}

enum MarkdownPreprocessor {
  private static let umlLanguages: Set<String> = ["uml", "puml", "plantuml"]
  private static let dotLanguages: Set<String> = ["dot", "graphviz"]
  private static let d2Languages: Set<String> = ["d2"]

  static func preprocess(_ raw: String) -> PreprocessedMarkdown {
    let normalized = raw
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")

    let (frontmatter, bodyAfterFrontmatter) = extractFrontmatter(from: normalized)
    let extracted = extractDiagramBlocks(from: bodyAfterFrontmatter)
    return PreprocessedMarkdown(
      frontmatter: frontmatter,
      markdownBody: extracted.body,
      umlBlocks: extracted.umlBlocks,
      dotBlocks: extracted.dotBlocks,
      d2Blocks: extracted.d2Blocks
    )
  }

  static func estimateWordCount(for text: String) -> Int {
    let stripped = text
      .replacingOccurrences(of: #"```[\s\S]*?```"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"`[^`]+`"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"[#*_>|[\]()]"#, with: " ", options: .regularExpression)
    return stripped.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
  }

  static func estimateReadingMinutes(for text: String) -> Int {
    let words = estimateWordCount(for: text)
    return max(1, Int(ceil(Double(words) / 225.0)))
  }

  static func toggleTaskCheckbox(in markdown: String, taskIndex: Int) -> String? {
    guard taskIndex >= 0 else { return nil }
    let usesCRLF = markdown.contains("\r\n")
    let normalized = markdown
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
    var lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

    var activeFenceChar: Character?
    var activeFenceLength = 0
    var currentTask = 0

    let pattern = #"^(\s*(?:[-*+]|\d+[.)])\s+\[)([ xX])(\])"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }

    for i in lines.indices {
      let line = lines[i]
      if let fenceChar = activeFenceChar {
        if isClosingFence(line, char: fenceChar, minLength: activeFenceLength) {
          activeFenceChar = nil
          activeFenceLength = 0
        }
        continue
      }
      if let opener = parseOpeningFence(line) {
        activeFenceChar = opener.char
        activeFenceLength = opener.length
        continue
      }

      let range = NSRange(line.startIndex..., in: line)
      if let match = regex.firstMatch(in: line, range: range),
        let stateRange = Range(match.range(at: 2), in: line)
      {
        if currentTask == taskIndex {
          let isChecked = line[stateRange].lowercased() == "x"
          let replacement = isChecked ? " " : "x"
          lines[i].replaceSubrange(stateRange, with: replacement)
          let joined = lines.joined(separator: "\n")
          return usesCRLF ? joined.replacingOccurrences(of: "\n", with: "\r\n") : joined
        }
        currentTask += 1
      }
    }

    return nil
  }

  private static func extractFrontmatter(from text: String) -> ([FrontmatterEntry], String) {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    guard let first = lines.first, first.trimmingCharacters(in: .whitespaces) == "---" else {
      return ([], text)
    }

    var closingIndex: Int?
    for index in 1..<lines.count {
      let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
      if trimmed == "---" || trimmed == "..." {
        closingIndex = index
        break
      }
    }

    guard let endIndex = closingIndex, endIndex > 1 else {
      return ([], text)
    }

    var entries: [FrontmatterEntry] = []
    for line in lines[1..<endIndex] {
      let str = String(line)
      let trimmed = str.trimmingCharacters(in: .whitespaces)
      if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
      guard !str.hasPrefix(" "), !str.hasPrefix("\t"),
        let colonIndex = str.firstIndex(of: ":")
      else {
        continue
      }

      let key = str[..<colonIndex].trimmingCharacters(in: .whitespaces)
      var value = str[str.index(after: colonIndex)...].trimmingCharacters(in: .whitespaces)
      if (value.hasPrefix("\"") && value.hasSuffix("\""))
        || (value.hasPrefix("'") && value.hasSuffix("'")),
        value.count >= 2
      {
        value = String(value.dropFirst().dropLast())
      }
      if !key.isEmpty && !value.isEmpty {
        entries.append(FrontmatterEntry(id: "\(entries.count)-\(key)", key: key, value: value))
      }
    }

    let remaining = lines[(endIndex + 1)...].joined(separator: "\n")
    return (entries, remaining)
  }

  private struct ExtractedDiagrams {
    let body: String
    let umlBlocks: [EmbeddedUMLBlock]
    let dotBlocks: [EmbeddedUMLBlock]
    let d2Blocks: [EmbeddedUMLBlock]
  }

  private static func diagramCategory(for language: String) -> String? {
    if umlLanguages.contains(language) { return "uml" }
    if dotLanguages.contains(language) { return "dot" }
    if d2Languages.contains(language) { return "d2" }
    return nil
  }

  private static func extractDiagramBlocks(from text: String) -> ExtractedDiagrams {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    var outputLines: [String] = []
    var umlBlocks: [EmbeddedUMLBlock] = []
    var dotBlocks: [EmbeddedUMLBlock] = []
    var d2Blocks: [EmbeddedUMLBlock] = []

    var index = 0
    var activeFenceChar: Character?
    var activeFenceLength = 0
    var activeLanguage: String?
    var activeCategory: String?
    var capturedLines: [String] = []

    func emitBlock(category: String, language: String, lines: [String]) {
      let source = lines.joined(separator: "\n")
      let blockID: String
      let hostHTML: String
      switch category {
      case "dot":
        blockID = "dot-\(dotBlocks.count)"
        dotBlocks.append(EmbeddedUMLBlock(id: blockID, source: source, language: language))
        hostHTML = "<div class=\"vellum-dot-host\" data-dot-id=\"\(blockID)\">"
          + "<div class=\"vellum-diagram-loading\">Rendering Graphviz diagram…</div>"
          + "</div>"
      case "d2":
        blockID = "d2-\(d2Blocks.count)"
        d2Blocks.append(EmbeddedUMLBlock(id: blockID, source: source, language: language))
        hostHTML = "<div class=\"vellum-d2-host\" data-d2-id=\"\(blockID)\">"
          + "<div class=\"vellum-diagram-loading\">Rendering D2 diagram…</div>"
          + "</div>"
      default:
        blockID = "uml-\(umlBlocks.count)"
        umlBlocks.append(EmbeddedUMLBlock(id: blockID, source: source, language: language))
        hostHTML = "<div class=\"vellum-uml-host\" data-uml-id=\"\(blockID)\">"
          + "<div class=\"vellum-diagram-loading\">Rendering UML…</div>"
          + "</div>"
      }
      outputLines.append("")
      outputLines.append(hostHTML)
      outputLines.append("")
    }

    while index < lines.count {
      let line = String(lines[index])
      if let fenceChar = activeFenceChar {
        if isClosingFence(line, char: fenceChar, minLength: activeFenceLength) {
          if let cat = activeCategory, let lang = activeLanguage {
            emitBlock(category: cat, language: lang, lines: capturedLines)
            capturedLines.removeAll()
          } else {
            outputLines.append(line)
          }
          activeFenceChar = nil
          activeFenceLength = 0
          activeLanguage = nil
          activeCategory = nil
        } else if activeCategory != nil {
          capturedLines.append(line)
        } else {
          outputLines.append(line)
        }
      } else if let opener = parseOpeningFence(line) {
        activeFenceChar = opener.char
        activeFenceLength = opener.length
        activeLanguage = opener.language
        activeCategory = diagramCategory(for: opener.language)
        if activeCategory == nil {
          outputLines.append(line)
        }
      } else {
        outputLines.append(line)
      }
      index += 1
    }

    // Flush an unterminated diagram block rather than silently dropping content.
    if let cat = activeCategory, let lang = activeLanguage, !capturedLines.isEmpty {
      emitBlock(category: cat, language: lang, lines: capturedLines)
    }

    return ExtractedDiagrams(
      body: outputLines.joined(separator: "\n"),
      umlBlocks: umlBlocks,
      dotBlocks: dotBlocks,
      d2Blocks: d2Blocks
    )
  }

  private static func parseOpeningFence(_ line: String) -> (char: Character, length: Int, language: String)? {
    let trimmed = line.drop { $0 == " " }
    let leadingSpaces = line.count - trimmed.count
    guard leadingSpaces <= 3, let first = trimmed.first, first == "`" || first == "~" else {
      return nil
    }

    let fenceRun = trimmed.prefix { $0 == first }
    guard fenceRun.count >= 3 else { return nil }

    let infoString = trimmed.dropFirst(fenceRun.count).trimmingCharacters(in: .whitespaces)
    if first == "`" && infoString.contains("`") {
      return nil
    }

    let language = infoString
      .split(whereSeparator: { $0.isWhitespace || $0 == "{" || $0 == "," })
      .first?
      .lowercased() ?? ""

    return (first, fenceRun.count, language)
  }

  private static func isClosingFence(_ line: String, char: Character, minLength: Int) -> Bool {
    let trimmed = line.drop { $0 == " " }
    let leadingSpaces = line.count - trimmed.count
    guard leadingSpaces <= 3, let first = trimmed.first, first == char else {
      return false
    }

    let fenceRun = trimmed.prefix { $0 == char }
    guard fenceRun.count >= minLength else { return false }

    let tail = trimmed.dropFirst(fenceRun.count).trimmingCharacters(in: .whitespaces)
    return tail.isEmpty
  }
}
