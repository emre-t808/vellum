import Foundation

enum DocumentKind: String, Sendable, CaseIterable, Identifiable {
  case markdown
  case html
  case mermaid
  case uml
  case ipynb
  case json
  case jsonl
  case csv
  case diff
  case svg
  case graphviz
  case d2
  case vegalite

  var id: String { rawValue }

  var badgeLabel: String {
    switch self {
    case .markdown: "MD"
    case .html: "HTML"
    case .mermaid: "Mermaid"
    case .uml: "UML"
    case .ipynb: "IPYNB"
    case .json: "JSON"
    case .jsonl: "JSONL"
    case .csv: "CSV"
    case .diff: "DIFF"
    case .svg: "SVG"
    case .graphviz: "DOT"
    case .d2: "D2"
    case .vegalite: "Vega"
    }
  }

  var displayName: String {
    switch self {
    case .markdown: "Markdown"
    case .html: "HTML"
    case .mermaid: "Mermaid"
    case .uml: "UML"
    case .ipynb: "Jupyter Notebook"
    case .json: "JSON"
    case .jsonl: "JSONL"
    case .csv: "CSV / TSV"
    case .diff: "Diff"
    case .svg: "SVG"
    case .graphviz: "Graphviz DOT"
    case .d2: "D2"
    case .vegalite: "Vega-Lite"
    }
  }

  var symbolName: String {
    switch self {
    case .markdown: "doc.plaintext"
    case .html: "globe"
    case .mermaid: "point.3.connected.trianglepath.dotted"
    case .uml: "rectangle.3.group"
    case .ipynb: "book.pages"
    case .json: "curlybraces"
    case .jsonl: "list.bullet.rectangle"
    case .csv: "tablecells"
    case .diff: "plus.forwardslash.minus"
    case .svg: "photo.artframe"
    case .graphviz: "circle.grid.cross"
    case .d2: "square.on.square.dashed"
    case .vegalite: "chart.bar.xaxis"
    }
  }

  var isDiagramStage: Bool {
    switch self {
    case .mermaid, .uml, .svg, .graphviz, .d2, .vegalite: true
    default: false
    }
  }

  var filterCategory: String {
    switch self {
    case .markdown, .ipynb: "Markdown"
    case .mermaid, .uml, .svg, .graphviz, .d2, .vegalite: "Diagrams"
    case .json, .jsonl, .csv, .diff: "Data"
    case .html: "HTML"
    }
  }

  var preferredFileExtension: String {
    switch self {
    case .markdown: "md"
    case .html: "html"
    case .mermaid: "mmd"
    case .uml: "puml"
    case .ipynb: "ipynb"
    case .json: "json"
    case .jsonl: "jsonl"
    case .csv: "csv"
    case .diff: "diff"
    case .svg: "svg"
    case .graphviz: "dot"
    case .d2: "d2"
    case .vegalite: "vl.json"
    }
  }

  static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn"]
  static let htmlExtensions: Set<String> = ["html", "htm", "xhtml"]
  static let mermaidExtensions: Set<String> = ["mmd", "mermaid"]
  static let umlExtensions: Set<String> = ["puml", "plantuml", "uml", "iuml", "wsd"]
  static let ipynbExtensions: Set<String> = ["ipynb"]
  static let jsonExtensions: Set<String> = ["json"]
  static let jsonlExtensions: Set<String> = ["jsonl", "ndjson"]
  static let csvExtensions: Set<String> = ["csv", "tsv"]
  static let diffExtensions: Set<String> = ["diff", "patch"]
  static let svgExtensions: Set<String> = ["svg"]
  static let graphvizExtensions: Set<String> = ["dot", "gv"]
  static let d2Extensions: Set<String> = ["d2"]
  static let vegaliteSuffixes: [String] = [".vl.json", ".vg.json"]

  static var supportedExtensions: Set<String> {
    markdownExtensions
      .union(htmlExtensions)
      .union(mermaidExtensions)
      .union(umlExtensions)
      .union(ipynbExtensions)
      .union(jsonExtensions)
      .union(jsonlExtensions)
      .union(csvExtensions)
      .union(diffExtensions)
      .union(svgExtensions)
      .union(graphvizExtensions)
      .union(d2Extensions)
  }

  static func isSupported(url: URL) -> Bool {
    let lowerName = url.lastPathComponent.lowercased()
    if vegaliteSuffixes.contains(where: { lowerName.hasSuffix($0) }) {
      return true
    }
    return supportedExtensions.contains(url.pathExtension.lowercased())
  }

  static func detect(url: URL, content: String? = nil) -> DocumentKind {
    let lowerName = url.lastPathComponent.lowercased()
    if vegaliteSuffixes.contains(where: { lowerName.hasSuffix($0) }) {
      return .vegalite
    }

    let ext = url.pathExtension.lowercased()
    if markdownExtensions.contains(ext) { return .markdown }
    if htmlExtensions.contains(ext) { return .html }
    if mermaidExtensions.contains(ext) { return .mermaid }
    if umlExtensions.contains(ext) { return .uml }
    if ipynbExtensions.contains(ext) { return .ipynb }
    if jsonlExtensions.contains(ext) { return .jsonl }
    if csvExtensions.contains(ext) { return .csv }
    if diffExtensions.contains(ext) { return .diff }
    if svgExtensions.contains(ext) { return .svg }
    if graphvizExtensions.contains(ext) { return .graphviz }
    if d2Extensions.contains(ext) { return .d2 }

    if jsonExtensions.contains(ext) {
      if let content, let specialized = sniffJSONKind(content: content) {
        return specialized
      }
      return .json
    }

    if let content {
      return sniff(content: content)
    }
    return .markdown
  }

  static func sniff(content: String) -> DocumentKind {
    let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
    let lowered = trimmed.lowercased()

    if lowered.hasPrefix("<!doctype html") || lowered.hasPrefix("<html") {
      return .html
    }

    if lowered.hasPrefix("<svg") || (lowered.hasPrefix("<?xml") && lowered.contains("<svg")) {
      return .svg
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

    if isUnifiedDiff(trimmed) {
      return .diff
    }

    if let jsonKind = sniffJSONKind(content: trimmed) {
      return jsonKind
    }

    if isValidJSON(trimmed) {
      return .json
    }

    if isJSONL(trimmed) {
      return .jsonl
    }

    let dotPrefixes = ["digraph ", "digraph{", "strict digraph ", "strict graph ", "graph {"]
    if dotPrefixes.contains(where: { firstLine.lowercased().hasPrefix($0) }) {
      return .graphviz
    }

    if looksLikeDelimitedTable(trimmed) {
      return .csv
    }

    return .markdown
  }

  private static func sniffJSONKind(content: String) -> DocumentKind? {
    let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.hasPrefix("{") || trimmed.hasPrefix("[") else { return nil }
    if trimmed.contains("vega.github.io/schema/vega"), isValidJSON(trimmed) {
      return .vegalite
    }
    if trimmed.contains("\"nbformat\""), trimmed.contains("\"cells\""), isValidJSON(trimmed) {
      return .ipynb
    }
    return nil
  }

  private static func isValidJSON(_ text: String) -> Bool {
    guard text.hasPrefix("{") || text.hasPrefix("["),
      let data = text.data(using: .utf8)
    else {
      return false
    }
    return (try? JSONSerialization.jsonObject(with: data)) != nil
  }

  private static func isJSONL(_ text: String) -> Bool {
    let lines = text
      .split(whereSeparator: \.isNewline)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    guard lines.count >= 2 else { return false }
    let sample = lines.prefix(5)
    for line in sample {
      guard line.hasPrefix("{"), let data = line.data(using: .utf8),
        (try? JSONSerialization.jsonObject(with: data)) is [String: Any]
      else {
        return false
      }
    }
    return true
  }

  private static func isUnifiedDiff(_ text: String) -> Bool {
    if text.hasPrefix("diff --git ") { return true }
    if text.hasPrefix("--- ") && text.contains("\n+++ ") && text.contains("\n@@ ") {
      return true
    }
    if text.hasPrefix("@@ ") && text.contains(" @@") {
      return true
    }
    return false
  }

  private static func looksLikeDelimitedTable(_ text: String) -> Bool {
    let lines = text
      .split(whereSeparator: \.isNewline)
      .map { String($0).trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    guard lines.count >= 2 else { return false }
    if lines.contains(where: { $0.hasPrefix("#") || $0.hasPrefix("```") || $0.hasPrefix("- ") }) {
      return false
    }
    for delimiter: Character in ["\t", ","] {
      let counts = lines.prefix(6).map { countFields(in: $0, delimiter: delimiter) }
      guard let first = counts.first, first >= 2 else { continue }
      if counts.allSatisfy({ $0 == first }) {
        return true
      }
    }
    return false
  }

  private static func countFields(in line: String, delimiter: Character) -> Int {
    var count = 1
    var inQuotes = false
    for ch in line {
      if ch == "\"" {
        inQuotes.toggle()
      } else if ch == delimiter && !inQuotes {
        count += 1
      }
    }
    return count
  }
}
