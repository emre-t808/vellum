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

struct PreprocessedMarkdown: Sendable {
  let frontmatter: [FrontmatterEntry]
  let markdownBody: String
  let umlBlocks: [EmbeddedUMLBlock]
}

enum MarkdownPreprocessor {
  private static let umlLanguages: Set<String> = ["uml", "puml", "plantuml"]

  static func preprocess(_ raw: String) -> PreprocessedMarkdown {
    let normalized = raw
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")

    let (frontmatter, bodyAfterFrontmatter) = extractFrontmatter(from: normalized)
    let (processedBody, umlBlocks) = extractUMLBlocks(from: bodyAfterFrontmatter)
    return PreprocessedMarkdown(
      frontmatter: frontmatter,
      markdownBody: processedBody,
      umlBlocks: umlBlocks
    )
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

  private static func extractUMLBlocks(from text: String) -> (String, [EmbeddedUMLBlock]) {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    var outputLines: [String] = []
    var umlBlocks: [EmbeddedUMLBlock] = []

    var index = 0
    var activeFenceChar: Character?
    var activeFenceLength = 0
    var activeLanguage: String?
    var capturedUMLLines: [String] = []

    while index < lines.count {
      let line = String(lines[index])
      if let fenceChar = activeFenceChar {
        if isClosingFence(line, char: fenceChar, minLength: activeFenceLength) {
          if let lang = activeLanguage, umlLanguages.contains(lang) {
            let blockID = "uml-\(umlBlocks.count)"
            let source = capturedUMLLines.joined(separator: "\n")
            umlBlocks.append(EmbeddedUMLBlock(id: blockID, source: source, language: lang))
            outputLines.append("")
            outputLines.append(
              "<div class=\"vellum-uml-host\" data-uml-id=\"\(blockID)\">"
                + "<div class=\"vellum-diagram-loading\">Rendering UML…</div>"
                + "</div>"
            )
            outputLines.append("")
            capturedUMLLines.removeAll()
          } else {
            outputLines.append(line)
          }
          activeFenceChar = nil
          activeFenceLength = 0
          activeLanguage = nil
        } else if let lang = activeLanguage, umlLanguages.contains(lang) {
          capturedUMLLines.append(line)
        } else {
          outputLines.append(line)
        }
      } else if let opener = parseOpeningFence(line) {
        activeFenceChar = opener.char
        activeFenceLength = opener.length
        activeLanguage = opener.language
        if !umlLanguages.contains(opener.language) {
          outputLines.append(line)
        }
      } else {
        outputLines.append(line)
      }
      index += 1
    }

    // Flush an unterminated UML block rather than silently dropping content.
    if let lang = activeLanguage, umlLanguages.contains(lang), !capturedUMLLines.isEmpty {
      let blockID = "uml-\(umlBlocks.count)"
      let source = capturedUMLLines.joined(separator: "\n")
      umlBlocks.append(EmbeddedUMLBlock(id: blockID, source: source, language: lang))
      outputLines.append(
        "<div class=\"vellum-uml-host\" data-uml-id=\"\(blockID)\">"
          + "<div class=\"vellum-diagram-loading\">Rendering UML…</div>"
          + "</div>"
      )
    }

    return (outputLines.joined(separator: "\n"), umlBlocks)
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
