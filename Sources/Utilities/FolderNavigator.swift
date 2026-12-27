import Foundation

struct FolderDocumentSummary: Identifiable, Sendable, Hashable {
  let url: URL
  let kind: DocumentKind
  let title: String
  let snippet: String
  let tags: [String]
  let fileSize: Int64
  let modifiedDate: Date?
  let readingMinutes: Int?

  var id: URL { url }

  var formattedSize: String {
    ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
  }
}

enum FolderNavigator {
  static func supportedFiles(in directory: URL) -> [URL] {
    let fm = FileManager.default
    guard let contents = try? fm.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
      options: [.skipsHiddenFiles]
    ) else {
      return []
    }

    return contents
      .filter { url in
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey]),
          values.isDirectory != true
        else {
          return false
        }
        return DocumentKind.isSupported(url: url)
      }
      .map(\.standardizedFileURL)
      .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
  }

  static func position(of currentURL: URL) -> (index: Int, total: Int)? {
    let standardized = currentURL.standardizedFileURL
    let files = supportedFiles(in: standardized.deletingLastPathComponent())
    guard let idx = files.firstIndex(of: standardized) else { return nil }
    return (idx, files.count)
  }

  static func sibling(of currentURL: URL, offset: Int) -> (url: URL, index: Int, total: Int)? {
    let standardized = currentURL.standardizedFileURL
    let files = supportedFiles(in: standardized.deletingLastPathComponent())
    guard files.count > 1, let idx = files.firstIndex(of: standardized) else { return nil }
    let nextIdx = ((idx + offset) % files.count + files.count) % files.count
    return (files[nextIdx], nextIdx, files.count)
  }

  static func summarize(directory: URL) async -> [FolderDocumentSummary] {
    let urls = supportedFiles(in: directory)
    return await Task.detached(priority: .userInitiated) {
      urls.map { summarizeFile($0) }
    }.value
  }

  private static func summarizeFile(_ url: URL) -> FolderDocumentSummary {
    let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
    let size = Int64(values?.fileSize ?? 0)
    let modified = values?.contentModificationDate

    let sampleData = readPrefix(of: url, maxBytes: 12_288)
    let text = sampleData.flatMap { String(data: $0, encoding: .utf8) ?? String(data: $0, encoding: .isoLatin1) } ?? ""
    let kind = DocumentKind.detect(url: url, content: text)

    var title = url.deletingPathExtension().lastPathComponent
    var tags: [String] = []
    var snippet = ""
    var readingMinutes: Int?

    if kind == .markdown {
      let pre = MarkdownPreprocessor.preprocess(text)
      if let titleEntry = pre.frontmatter.first(where: { $0.key.lowercased() == "title" }) {
        title = titleEntry.value
      } else if let heading = firstMarkdownHeading(in: pre.markdownBody) {
        title = heading
      }
      if let tagsEntry = pre.frontmatter.first(where: { $0.key.lowercased() == "tags" }) {
        tags = parseTags(tagsEntry.value)
      }
      snippet = cleanSnippet(from: pre.markdownBody)
      readingMinutes = max(1, MarkdownPreprocessor.estimateReadingMinutes(for: text))
    } else if kind == .ipynb {
      title = extractNotebookTitle(from: text) ?? title
      snippet = "Jupyter notebook"
    } else if kind == .diff {
      let files = text.components(separatedBy: .newlines).filter { $0.hasPrefix("diff --git ") || $0.hasPrefix("+++ ") }.count
      snippet = files > 0 ? "\(files) file change(s)" : cleanSnippet(from: text)
    } else if kind == .csv {
      let rows = text.components(separatedBy: .newlines).filter { !$0.isEmpty }.count
      snippet = rows > 0 ? "\(max(0, rows - 1))+ data rows" : "Tabular data"
    } else if kind == .jsonl {
      let lines = text.components(separatedBy: .newlines).filter { !$0.isEmpty }.count
      snippet = "\(lines)+ JSON records"
    } else {
      snippet = cleanSnippet(from: text)
    }

    return FolderDocumentSummary(
      url: url,
      kind: kind,
      title: title,
      snippet: snippet,
      tags: tags,
      fileSize: size,
      modifiedDate: modified,
      readingMinutes: readingMinutes
    )
  }

  private static func readPrefix(of url: URL, maxBytes: Int) -> Data? {
    guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
    defer { try? handle.close() }
    return try? handle.read(upToCount: maxBytes)
  }

  private static func firstMarkdownHeading(in text: String) -> String? {
    for line in text.components(separatedBy: .newlines) {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.hasPrefix("# ") {
        let heading = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
        if !heading.isEmpty { return heading }
      }
    }
    return nil
  }

  private static func parseTags(_ raw: String) -> [String] {
    raw
      .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
      .split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'")) }
      .filter { !$0.isEmpty }
      .prefix(4)
      .map { $0 }
  }

  private static func extractNotebookTitle(from text: String) -> String? {
    guard let data = text.data(using: .utf8),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let cells = json["cells"] as? [[String: Any]]
    else {
      return nil
    }
    for cell in cells where (cell["cell_type"] as? String) == "markdown" {
      if let source = cell["source"] as? [String] {
        if let heading = firstMarkdownHeading(in: source.joined()) { return heading }
      } else if let source = cell["source"] as? String {
        if let heading = firstMarkdownHeading(in: source) { return heading }
      }
    }
    return nil
  }

  private static func cleanSnippet(from text: String) -> String {
    let lines = text.components(separatedBy: .newlines)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { line in
        !line.isEmpty
          && !line.hasPrefix("#")
          && !line.hasPrefix("```")
          && !line.hasPrefix("~~~")
          && !line.hasPrefix("<div class=\"vellum-")
          && !line.hasPrefix("---")
      }
    let joined = lines.joined(separator: " ")
      .replacingOccurrences(of: "**", with: "")
      .replacingOccurrences(of: "`", with: "")
    if joined.count <= 140 { return joined }
    return String(joined.prefix(137)) + "…"
  }
}
