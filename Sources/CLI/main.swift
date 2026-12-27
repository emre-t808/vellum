import Foundation

private func resolveVersion() -> String {
  let executableURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
  let infoPlistURL = executableURL
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appendingPathComponent("Info.plist")
  if let dict = NSDictionary(contentsOf: infoPlistURL),
    let bundleVersion = dict["CFBundleShortVersionString"] as? String,
    !bundleVersion.isEmpty
  {
    return bundleVersion
  }
  return "2.0.0"
}

private let version = resolveVersion()

private func printHelp() {
  let text = """
  vellum — Instant offline reader for Markdown, HTML, diagrams, notebooks, and data.

  USAGE:
    vellum <file> [file2 ...]     Open one or more files in Vellum
    vellum <directory>            Open directory Contact Sheet in Vellum
    vellum --clipboard            Render current clipboard contents in Vellum
    <cmd> | vellum                Read piped stdin and render in Vellum
    vellum --version              Show version
    vellum --help                 Show this help message
  """
  print(text)
}

private func runOpen(_ args: [String]) -> Int32 {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
  process.arguments = args
  do {
    try process.run()
    process.waitUntilExit()
    return process.terminationStatus
  } catch {
    fputs("vellum: failed to invoke open: \(error.localizedDescription)\n", stderr)
    return 1
  }
}

private func openVellumURL(_ urlString: String) -> Int32 {
  runOpen([urlString])
}

private func sniffTempExtension(_ text: String) -> String {
  let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
  let lower = trimmed.lowercased()
  if lower.hasPrefix("<!doctype html") || lower.hasPrefix("<html") { return "html" }
  if lower.hasPrefix("<svg") || (lower.hasPrefix("<?xml") && lower.contains("<svg")) { return "svg" }
  if lower.hasPrefix("@start") { return "puml" }
  if lower.hasPrefix("diff --git ") || (lower.hasPrefix("--- ") && trimmed.contains("\n+++ ")) { return "diff" }
  if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
    if trimmed.contains("vega.github.io/schema/vega") { return "vl.json" }
    if trimmed.contains("\"nbformat\"") && trimmed.contains("\"cells\"") { return "ipynb" }
    if let data = trimmed.data(using: .utf8), (try? JSONSerialization.jsonObject(with: data)) != nil {
      return "json"
    }
  }
  let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
  if ["flowchart ", "graph ", "sequenceDiagram", "classDiagram", "stateDiagram", "erDiagram", "gantt"].contains(where: { firstLine.hasPrefix($0) }) {
    return "mmd"
  }
  if firstLine.lowercased().hasPrefix("digraph ") { return "dot" }
  let lines = trimmed.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
  if lines.count >= 2 && lines.prefix(3).allSatisfy({ $0.hasPrefix("{") && $0.hasSuffix("}") }) {
    return "jsonl"
  }
  return "md"
}

let args = Array(CommandLine.arguments.dropFirst())

if args.contains("--help") || args.contains("-h") {
  printHelp()
  exit(0)
}

if args.contains("--version") || args.contains("-v") {
  print("vellum \(version)")
  exit(0)
}

if args.contains("--clipboard") {
  exit(openVellumURL("vellum://clipboard"))
}

// Handle piped stdin when no file arguments are passed.
if args.isEmpty && isatty(STDIN_FILENO) == 0 {
  let data = FileHandle.standardInput.readDataToEndOfFile()
  guard !data.isEmpty else {
    fputs("vellum: no input received on stdin\n", stderr)
    exit(1)
  }
  let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
  let ext = sniffTempExtension(text)
  let stamp = Int(Date().timeIntervalSince1970 * 1000)
  let tempURL = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("vellum-stdin-\(stamp).\(ext)")
  do {
    try data.write(to: tempURL, options: .atomic)
  } catch {
    fputs("vellum: failed to write temp file: \(error.localizedDescription)\n", stderr)
    exit(1)
  }
  exit(runOpen(["-a", "Vellum", tempURL.path]))
}

if args.isEmpty {
  exit(runOpen(["-a", "Vellum"]))
}

let fm = FileManager.default
var exitCode: Int32 = 0
for arg in args {
  let expanded = (arg as NSString).expandingTildeInPath
  let resolved = URL(fileURLWithPath: expanded).standardizedFileURL
  guard fm.fileExists(atPath: resolved.path) else {
    fputs("vellum: file not found: \(arg)\n", stderr)
    exitCode = 1
    continue
  }
  var isDir: ObjCBool = false
  fm.fileExists(atPath: resolved.path, isDirectory: &isDir)
  if isDir.boolValue {
    var comps = URLComponents()
    comps.scheme = "vellum"
    comps.host = "folder"
    comps.queryItems = [URLQueryItem(name: "path", value: resolved.path)]
    if let urlString = comps.string {
      exitCode = max(exitCode, openVellumURL(urlString))
    }
  } else {
    exitCode = max(exitCode, runOpen(["-a", "Vellum", resolved.path]))
  }
}
exit(exitCode)
