import Foundation
import UniformTypeIdentifiers
import WebKit

@MainActor
final class VellumSchemeHandler: NSObject, WKURLSchemeHandler {
  static let scheme = "vellum"
  static let host = "local"
  static let renderPath = "/__doc__/__render__.html"

  var documentDirectory: URL? {
    didSet {
      allowedRootDirectory = documentDirectory.map { Self.findAllowedRoot(startingAt: $0) }
    }
  }
  private(set) var allowedRootDirectory: URL?
  var renderedHTMLProvider: (() -> Data?)?

  private var activeTasks: Set<ObjectIdentifier> = []

  func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
    let taskID = ObjectIdentifier(urlSchemeTask as AnyObject)
    activeTasks.insert(taskID)
    defer { activeTasks.remove(taskID) }

    guard let url = urlSchemeTask.request.url else {
      fail(urlSchemeTask, taskID: taskID, status: 400, message: "Invalid URL")
      return
    }

    let path = url.path

    if path == Self.renderPath {
      guard let data = renderedHTMLProvider?() else {
        fail(urlSchemeTask, taskID: taskID, status: 404, message: "No rendered HTML available")
        return
      }
      respond(
        urlSchemeTask,
        taskID: taskID,
        url: url,
        data: data,
        mimeType: "text/html; charset=utf-8",
        cacheControl: "no-store"
      )
      return
    }

    if path.hasPrefix("/__app__/") {
      let relative = String(path.dropFirst("/__app__/".count))
      serveAppAsset(relativePath: relative, url: url, task: urlSchemeTask, taskID: taskID)
      return
    }

    if path.hasPrefix("/__doc__/") {
      let relative = String(path.dropFirst("/__doc__/".count))
      serveDocumentAsset(relativePath: relative, url: url, task: urlSchemeTask, taskID: taskID)
      return
    }

    fail(urlSchemeTask, taskID: taskID, status: 404, message: "Not found")
  }

  func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
    activeTasks.remove(ObjectIdentifier(urlSchemeTask as AnyObject))
  }

  nonisolated static func isPathAllowed(_ candidate: URL, inside root: URL) -> Bool {
    let resolvedRoot = root.standardizedFileURL.resolvingSymlinksInPath()
    let resolvedCandidate = candidate.standardizedFileURL.resolvingSymlinksInPath()
    let rootPrefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : resolvedRoot.path + "/"
    return resolvedCandidate.path == resolvedRoot.path || resolvedCandidate.path.hasPrefix(rootPrefix)
  }

  nonisolated static func findAllowedRoot(startingAt directory: URL) -> URL {
    let fm = FileManager.default
    var current = directory.standardizedFileURL
    let rootPath = "/"
    var depth = 0
    while depth < 12 && current.path != rootPath {
      let gitDir = current.appendingPathComponent(".git")
      if fm.fileExists(atPath: gitDir.path) {
        return current
      }
      let parent = current.deletingLastPathComponent().standardizedFileURL
      if parent == current { break }
      current = parent
      depth += 1
    }
    return directory.standardizedFileURL
  }

  private func serveAppAsset(relativePath: String, url: URL, task: WKURLSchemeTask, taskID: ObjectIdentifier) {
    guard let webRoot = Bundle.main.resourceURL?.appendingPathComponent("Web", isDirectory: true).standardizedFileURL else {
      fail(task, taskID: taskID, status: 404, message: "Web bundle missing")
      return
    }

    let webRootDir = URL(fileURLWithPath: webRoot.path, isDirectory: true)
    let decoded = relativePath.removingPercentEncoding ?? relativePath
    let candidate = URL(fileURLWithPath: decoded, relativeTo: webRootDir).standardizedFileURL
    guard Self.isPathAllowed(candidate, inside: webRootDir) else {
      fail(task, taskID: taskID, status: 403, message: "Forbidden")
      return
    }

    serveFile(candidate, url: url, task: task, taskID: taskID)
  }

  private func serveDocumentAsset(relativePath: String, url: URL, task: WKURLSchemeTask, taskID: ObjectIdentifier) {
    guard let docDir = documentDirectory?.standardizedFileURL else {
      fail(task, taskID: taskID, status: 404, message: "No active document directory")
      return
    }

    let docRootDir = URL(fileURLWithPath: docDir.path, isDirectory: true)
    let allowedRoot = allowedRootDirectory ?? docRootDir
    let decoded = relativePath.removingPercentEncoding ?? relativePath
    let candidate = URL(fileURLWithPath: decoded, relativeTo: docRootDir).standardizedFileURL

    guard Self.isPathAllowed(candidate, inside: allowedRoot) else {
      fail(task, taskID: taskID, status: 403, message: "Forbidden: outside document root")
      return
    }

    serveFile(candidate, url: url, task: task, taskID: taskID)
  }

  private func serveFile(_ fileURL: URL, url: URL, task: WKURLSchemeTask, taskID: ObjectIdentifier) {
    var isDir: ObjCBool = false
    guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDir), !isDir.boolValue else {
      fail(task, taskID: taskID, status: 404, message: "File not found: \(fileURL.lastPathComponent)")
      return
    }

    guard let data = try? Data(contentsOf: fileURL) else {
      fail(task, taskID: taskID, status: 500, message: "Unreadable file")
      return
    }

    let mime = Self.mimeType(for: fileURL)
    respond(task, taskID: taskID, url: url, data: data, mimeType: mime, cacheControl: "no-cache")
  }

  private func respond(
    _ task: WKURLSchemeTask,
    taskID: ObjectIdentifier,
    url: URL,
    data: Data,
    mimeType: String,
    cacheControl: String
  ) {
    guard activeTasks.contains(taskID) else { return }
    let headers = [
      "Content-Type": mimeType,
      "Content-Length": "\(data.count)",
      "Cache-Control": cacheControl,
      "Access-Control-Allow-Origin": "*",
    ]
    guard let response = HTTPURLResponse(
      url: url,
      statusCode: 200,
      httpVersion: "HTTP/1.1",
      headerFields: headers
    ) else {
      return
    }
    task.didReceive(response)
    task.didReceive(data)
    task.didFinish()
  }

  private func fail(_ task: WKURLSchemeTask, taskID: ObjectIdentifier, status: Int, message: String) {
    guard activeTasks.contains(taskID) else { return }
    let body = Data(message.utf8)
    let url = task.request.url ?? URL(string: "\(Self.scheme)://\(Self.host)/")!
    if let response = HTTPURLResponse(
      url: url,
      statusCode: status,
      httpVersion: "HTTP/1.1",
      headerFields: [
        "Content-Type": "text/plain; charset=utf-8",
        "Content-Length": "\(body.count)",
      ]
    ) {
      task.didReceive(response)
      task.didReceive(body)
    }
    task.didFinish()
  }

  static func mimeType(for url: URL) -> String {
    switch url.pathExtension.lowercased() {
    case "js", "mjs": "application/javascript; charset=utf-8"
    case "css": "text/css; charset=utf-8"
    case "html", "htm": "text/html; charset=utf-8"
    case "svg": "image/svg+xml"
    case "json", "jsonl", "ndjson": "application/json; charset=utf-8"
    case "md", "markdown": "text/markdown; charset=utf-8"
    case "png": "image/png"
    case "jpg", "jpeg": "image/jpeg"
    case "gif": "image/gif"
    case "webp": "image/webp"
    case "woff2": "font/woff2"
    case "woff": "font/woff"
    case "ttf": "font/ttf"
    default:
      UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }
  }
}
