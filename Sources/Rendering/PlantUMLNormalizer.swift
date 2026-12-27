import Foundation

enum PlantUMLNormalizer {
  private static let startDirectiveRegex = try! NSRegularExpression(
    pattern: #"(?m)^\s*@start\w+"#,
    options: [.caseInsensitive]
  )
  private static let pragmaLayoutRegex = try! NSRegularExpression(
    pattern: #"(?m)^\s*!pragma\s+layout\b"#,
    options: [.caseInsensitive]
  )

  static func normalize(_ raw: String, useSmetana: Bool) -> String {
    let trimmed = raw
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
      .trimmingCharacters(in: .whitespacesAndNewlines)

    var result = trimmed
    let fullRange = NSRange(result.startIndex..., in: result)
    let hasStart = startDirectiveRegex.firstMatch(in: result, range: fullRange) != nil

    if !hasStart {
      result = "@startuml\n\(result)\n@enduml"
    }

    guard useSmetana else { return result }

    let checkRange = NSRange(result.startIndex..., in: result)
    let hasLayoutPragma = pragmaLayoutRegex.firstMatch(in: result, range: checkRange) != nil
    guard !hasLayoutPragma else { return result }

    var lines = result.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    if let startIndex = lines.firstIndex(where: {
      $0.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("@start")
    }) {
      lines.insert("!pragma layout smetana", at: startIndex + 1)
      return lines.joined(separator: "\n")
    }

    return result
  }
}
