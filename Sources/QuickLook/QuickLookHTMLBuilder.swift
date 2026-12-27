import Foundation

enum QuickLookHTMLBuilder {
  static let baseCSS = """
  :root {
    --bg: #ffffff; --surface: #f6f6f8; --ink: #1d1d1f; --ink-soft: #3a3a3c;
    --muted: #6e6e73; --border: #e5e5ea; --accent: #0066cc;
    --add-bg: rgba(26,127,55,0.12); --add-ink: #1a7f37;
    --del-bg: rgba(207,34,46,0.12); --del-ink: #cf222e;
  }
  @media (prefers-color-scheme: dark) {
    :root {
      --bg: #141416; --surface: #1e1e22; --ink: #ececef; --ink-soft: #d1d1d6;
      --muted: #8e8e93; --border: #2c2c32; --accent: #58a6ff;
      --add-bg: rgba(63,185,80,0.16); --add-ink: #3fb950;
      --del-bg: rgba(248,81,73,0.16); --del-ink: #ff7b72;
    }
  }
  * { box-sizing: border-box; }
  body {
    margin: 0; padding: 28px 34px; background: var(--bg); color: var(--ink);
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
    font-size: 14.5px; line-height: 1.65;
  }
  .ql-article { max-width: 820px; margin: 0 auto; }
  h1, h2, h3, h4 { color: var(--ink); letter-spacing: -0.02em; line-height: 1.28; margin: 1.4em 0 0.5em; }
  h1 { font-size: 1.9em; margin-top: 0; }
  h2 { font-size: 1.35em; border-bottom: 1px solid var(--border); padding-bottom: 0.25em; }
  p, li { color: var(--ink-soft); }
  code { font-family: ui-monospace, "SF Mono", Menlo, monospace; font-size: 0.86em; background: var(--surface); padding: 1px 5px; border-radius: 4px; }
  pre { background: var(--surface); border: 1px solid var(--border); border-radius: 8px; padding: 12px 14px; overflow-x: auto; font-size: 12.5px; line-height: 1.5; }
  pre code { background: none; padding: 0; }
  blockquote { margin: 1em 0; padding: 2px 14px; border-left: 3px solid var(--border); color: var(--muted); }
  table { width: 100%; border-collapse: collapse; margin: 1em 0; font-size: 13px; }
  th, td { border-bottom: 1px solid var(--border); padding: 7px 10px; text-align: left; }
  th { font-weight: 600; color: var(--ink); }
  .ql-pills { display: flex; flex-wrap: wrap; gap: 6px; margin-bottom: 16px; }
  .ql-pill { font-size: 11.5px; padding: 3px 9px; border-radius: 999px; background: var(--surface); border: 1px solid var(--border); color: var(--muted); }
  .ql-diff-add { background: var(--add-bg); color: var(--add-ink); }
  .ql-diff-del { background: var(--del-bg); color: var(--del-ink); }
  .ql-turn { padding: 10px 14px; margin: 10px 0; border-radius: 8px; border: 1px solid var(--border); background: var(--surface); }
  .ql-role { font-size: 10.5px; font-weight: 700; letter-spacing: 0.06em; color: var(--muted); margin-bottom: 4px; }
  """

  static func buildDocument(text: String, kind: DocumentKind, title: String) async -> String {
    let body = await buildBodyFragment(text: text, kind: kind, title: title)
    return """
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="utf-8" />
      <title>\(escapeHTML(title))</title>
      <style>\(baseCSS)</style>
    </head>
    <body>
      <main class="ql-article">\(body)</main>
    </body>
    </html>
    """
  }

  static func buildBodyFragment(text: String, kind: DocumentKind, title: String) async -> String {
    switch kind {
    case .markdown:
      return renderMarkdown(text)
    case .csv:
      return renderCSV(text)
    case .diff:
      return renderDiff(text)
    case .ipynb:
      return renderNotebook(text)
    case .jsonl:
      return renderJSONL(text)
    case .json, .vegalite:
      return renderPrettyJSON(text)
    case .svg:
      return "<div style=\"display:flex;justify-content:center;padding:16px;\">\(sanitizeSVG(text))</div>"
    case .html:
      return "<pre><code>\(escapeHTML(String(text.prefix(12_000))))</code></pre>"
    case .mermaid, .uml, .graphviz, .d2:
      return "<div class=\"ql-pills\"><span class=\"ql-pill\">\(escapeHTML(kind.displayName))</span></div><pre><code>\(escapeHTML(text))</code></pre>"
    }
  }

  static func escapeHTML(_ str: String) -> String {
    str
      .replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
      .replacingOccurrences(of: "\"", with: "&quot;")
  }

  static func sanitizeSVG(_ raw: String) -> String {
    var out = raw.replacingOccurrences(
      of: #"<script[\s\S]*?</script>"#,
      with: "",
      options: [.regularExpression, .caseInsensitive]
    )
    out = out.replacingOccurrences(
      of: #"<foreignObject[\s\S]*?</foreignObject>"#,
      with: "",
      options: [.regularExpression, .caseInsensitive]
    )
    out = out.replacingOccurrences(
      of: #"\s+on[a-zA-Z]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)"#,
      with: "",
      options: .regularExpression
    )
    return out
  }

  private static func renderInline(_ text: String) -> String {
    var out = escapeHTML(text)
    out = out.replacingOccurrences(
      of: #"\[([^\]]+)\]\((https?://[^)\s]+)\)"#,
      with: "<a href=\"$2\" style=\"color:var(--accent);text-decoration:none;\">$1</a>",
      options: .regularExpression
    )
    out = out.replacingOccurrences(of: #"`([^`]+)`"#, with: "<code>$1</code>", options: .regularExpression)
    out = out.replacingOccurrences(of: #"\*\*([^*]+)\*\*"#, with: "<strong>$1</strong>", options: .regularExpression)
    out = out.replacingOccurrences(of: #"\*([^*]+)\*"#, with: "<em>$1</em>", options: .regularExpression)
    return out
  }

  private static func renderMarkdown(_ raw: String) -> String {
    let pre = raw.replacingOccurrences(of: "\r\n", with: "\n")
    let lines = pre.components(separatedBy: "\n")
    var html: [String] = []
    var inCode = false
    var codeLang = ""
    var codeLines: [String] = []
    var tableRows: [[String]] = []
    var index = 0

    // Extract YAML frontmatter pills
    if let first = lines.first, first.trimmingCharacters(in: .whitespaces) == "---",
      let endIdx = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" })
    {
      var pills: [String] = []
      for line in lines[1..<endIdx] {
        let parts = line.split(separator: ":", maxSplits: 1)
        if parts.count == 2 {
          pills.append("<span class=\"ql-pill\"><strong>\(escapeHTML(parts[0].trimmingCharacters(in: .whitespaces))):</strong> \(escapeHTML(parts[1].trimmingCharacters(in: .whitespaces)))</span>")
        }
      }
      if !pills.isEmpty {
        html.append("<div class=\"ql-pills\">\(pills.joined())</div>")
      }
      index = endIdx + 1
    }

    func flushTable() {
      guard !tableRows.isEmpty else { return }
      html.append("<table><thead><tr>")
      for cell in tableRows[0] {
        html.append("<th>\(renderInline(cell))</th>")
      }
      html.append("</tr></thead><tbody>")
      for row in tableRows.dropFirst() {
        if row.allSatisfy({ $0.trimmingCharacters(in: CharacterSet(charactersIn: "-: ")).isEmpty }) { continue }
        html.append("<tr>")
        for cell in row {
          html.append("<td>\(renderInline(cell))</td>")
        }
        html.append("</tr>")
      }
      html.append("</tbody></table>")
      tableRows.removeAll()
    }

    while index < lines.count {
      let line = lines[index]
      let trimmed = line.trimmingCharacters(in: .whitespaces)

      if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
        flushTable()
        if inCode {
          html.append("<pre><code class=\"language-\(escapeHTML(codeLang))\">\(escapeHTML(codeLines.joined(separator: "\n")))</code></pre>")
          codeLines.removeAll()
          codeLang = ""
          inCode = false
        } else {
          inCode = true
          codeLang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        }
        index += 1
        continue
      }

      if inCode {
        codeLines.append(line)
        index += 1
        continue
      }

      if trimmed.hasPrefix("|") && trimmed.hasSuffix("|") {
        let cols = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "|"))
          .split(separator: "|", omittingEmptySubsequences: false)
          .map { $0.trimmingCharacters(in: .whitespaces) }
        tableRows.append(cols)
        index += 1
        continue
      } else {
        flushTable()
      }

      if trimmed.isEmpty {
        index += 1
        continue
      }

      if trimmed.hasPrefix("#") {
        let hashes = trimmed.prefix { $0 == "#" }
        let level = min(6, max(1, hashes.count))
        let content = trimmed.dropFirst(hashes.count).trimmingCharacters(in: .whitespaces)
        html.append("<h\(level)>\(renderInline(content))</h\(level)>")
      } else if trimmed == "---" || trimmed == "***" {
        html.append("<hr />")
      } else if trimmed.hasPrefix(">") {
        let content = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
        html.append("<blockquote>\(renderInline(content))</blockquote>")
      } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
        let item = String(trimmed.dropFirst(2))
        if item.hasPrefix("[x] ") || item.hasPrefix("[X] ") {
          let label = String(item.dropFirst(4))
          html.append("<p style=\"margin:0.35em 0;\"><input type=\"checkbox\" disabled checked style=\"margin-right:6px;\"/>\(renderInline(label))</p>")
        } else if item.hasPrefix("[ ] ") {
          let label = String(item.dropFirst(4))
          html.append("<p style=\"margin:0.35em 0;\"><input type=\"checkbox\" disabled style=\"margin-right:6px;\"/>\(renderInline(label))</p>")
        } else {
          html.append("<p>• \(renderInline(item))</p>")
        }
      } else {
        html.append("<p>\(renderInline(line))</p>")
      }

      index += 1
    }
    flushTable()
    return html.joined(separator: "\n")
  }

  private static func renderCSV(_ text: String) -> String {
    let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    guard let headerLine = lines.first else { return "<p>Empty CSV</p>" }
    let sep: Character = headerLine.filter({ $0 == "\t" }).count > headerLine.filter({ $0 == "," }).count ? "\t" : ","
    let headers = headerLine.split(separator: sep, omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: " \"")) }

    var out = ["<div class=\"ql-pills\"><span class=\"ql-pill\">\(max(0, lines.count - 1)) rows</span><span class=\"ql-pill\">\(headers.count) cols</span></div><table><thead><tr>"]
    for h in headers { out.append("<th>\(escapeHTML(h))</th>") }
    out.append("</tr></thead><tbody>")
    for rowLine in lines.dropFirst().prefix(200) {
      let cols = rowLine.split(separator: sep, omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: " \"")) }
      out.append("<tr>")
      for i in 0..<headers.count {
        out.append("<td>\(escapeHTML(i < cols.count ? cols[i] : ""))</td>")
      }
      out.append("</tr>")
    }
    out.append("</tbody></table>")
    return out.joined()
  }

  private static func renderDiff(_ text: String) -> String {
    let lines = text.components(separatedBy: .newlines).prefix(600)
    var out = ["<pre>"]
    for line in lines {
      if line.hasPrefix("+") && !line.hasPrefix("+++") {
        out.append("<div class=\"ql-diff-add\">\(escapeHTML(line))</div>")
      } else if line.hasPrefix("-") && !line.hasPrefix("---") {
        out.append("<div class=\"ql-diff-del\">\(escapeHTML(line))</div>")
      } else {
        out.append("<div>\(escapeHTML(line))</div>")
      }
    }
    out.append("</pre>")
    return out.joined()
  }

  private static func renderNotebook(_ text: String) -> String {
    guard let data = text.data(using: .utf8),
      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let cells = obj["cells"] as? [[String: Any]]
    else {
      return "<pre><code>\(escapeHTML(String(text.prefix(4000))))</code></pre>"
    }
    var out: [String] = ["<div class=\"ql-pills\"><span class=\"ql-pill\">Jupyter Notebook</span><span class=\"ql-pill\">\(cells.count) cells</span></div>"]
    for cell in cells {
      let type = cell["cell_type"] as? String ?? "raw"
      let src: String
      if let arr = cell["source"] as? [String] { src = arr.joined() }
      else { src = cell["source"] as? String ?? "" }
      if type == "markdown" {
        out.append(renderMarkdown(src))
      } else {
        let count = (cell["execution_count"] as? Int).map(String.init) ?? " "
        out.append("<div style=\"font-size:11px;color:var(--muted);\">In [\(count)]:</div><pre><code>\(escapeHTML(src))</code></pre>")
      }
    }
    return out.joined(separator: "\n")
  }

  private static func renderJSONL(_ text: String) -> String {
    let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    var out: [String] = ["<div class=\"ql-pills\"><span class=\"ql-pill\">JSONL</span><span class=\"ql-pill\">\(lines.count) records</span></div>"]
    for line in lines.prefix(100) {
      if let data = line.data(using: .utf8),
        let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
      {
        if let role = obj["role"] as? String {
          let content = (obj["content"] as? String) ?? String(describing: obj["content"] ?? "")
          out.append("<div class=\"ql-turn\"><div class=\"ql-role\">\(escapeHTML(role.uppercased()))</div><div>\(escapeHTML(content))</div></div>")
          continue
        }
      }
      out.append("<pre><code>\(escapeHTML(line))</code></pre>")
    }
    return out.joined(separator: "\n")
  }

  private static func renderPrettyJSON(_ text: String) -> String {
    if let data = text.data(using: .utf8),
      let obj = try? JSONSerialization.jsonObject(with: data),
      let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
      let str = String(data: pretty, encoding: .utf8)
    {
      return "<pre><code>\(escapeHTML(String(str.prefix(24_000))))</code></pre>"
    }
    return "<pre><code>\(escapeHTML(String(text.prefix(12_000))))</code></pre>"
  }
}
