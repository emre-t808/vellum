import Foundation

enum DocumentKind: String, Sendable, CaseIterable, Identifiable {
  case markdown
  case html
  case mermaid
  case uml

  var id: String { rawValue }

  var badgeLabel: String {
    switch self {
    case .markdown: "MD"
    case .html: "HTML"
    case .mermaid: "Mermaid"
    case .uml: "UML"
    }
  }

  var displayName: String {
    switch self {
    case .markdown: "Markdown"
    case .html: "HTML"
    case .mermaid: "Mermaid"
    case .uml: "UML"
    }
  }

  var symbolName: String {
    switch self {
    case .markdown: "doc.plaintext"
    case .html: "globe"
    case .mermaid: "point.3.connected.trianglepath.dotted"
    case .uml: "rectangle.3.group"
    }
  }

  static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn"]
  static let htmlExtensions: Set<String> = ["html", "htm", "xhtml"]
  static let mermaidExtensions: Set<String> = ["mmd", "mermaid"]
  static let umlExtensions: Set<String> = ["puml", "plantuml", "uml", "iuml", "wsd"]

  static var supportedExtensions: Set<String> {
    markdownExtensions
      .union(htmlExtensions)
      .union(mermaidExtensions)
      .union(umlExtensions)
  }

  static func isSupported(url: URL) -> Bool {
    supportedExtensions.contains(url.pathExtension.lowercased())
  }

  static func detect(url: URL, content: String? = nil) -> DocumentKind {
    let ext = url.pathExtension.lowercased()
    if markdownExtensions.contains(ext) { return .markdown }
    if htmlExtensions.contains(ext) { return .html }
    if mermaidExtensions.contains(ext) { return .mermaid }
    if umlExtensions.contains(ext) { return .uml }

    if let content {
      return sniff(content: content)
    }
    return .markdown
  }

  private static func sniff(content: String) -> DocumentKind {
    let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
    let lowered = trimmed.lowercased()

    if lowered.hasPrefix("<!doctype html") || lowered.hasPrefix("<html") {
      return .html
    }

    let plantUMLPrefixes = [
      "@startuml",
      "@startmindmap",
      "@startgantt",
      "@startwbs",
      "@startjson",
      "@startyaml",
      "@startditaa",
      "@startsalt",
      "@startebnf",
      "@startregex",
    ]
    if plantUMLPrefixes.contains(where: { lowered.hasPrefix($0) }) {
      return .uml
    }

    let firstLine = trimmed
      .split(whereSeparator: \.isNewline)
      .first?
      .trimmingCharacters(in: .whitespaces) ?? ""

    let mermaidPrefixes = [
      "graph ",
      "flowchart ",
      "sequenceDiagram",
      "classDiagram",
      "stateDiagram",
      "erDiagram",
      "gantt",
      "pie",
      "mindmap",
      "timeline",
      "gitGraph",
      "journey",
      "quadrantChart",
      "xychart-beta",
      "C4Context",
      "requirementDiagram",
      "sankey-beta",
    ]
    if mermaidPrefixes.contains(where: { firstLine.hasPrefix($0) }) {
      return .mermaid
    }

    return .markdown
  }
}
