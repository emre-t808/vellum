import XCTest
@testable import Vellum

final class Phase1And2UnitTests: XCTestCase {
  func testSchemeHandlerBlocksPathTraversal() {
    let root = URL(fileURLWithPath: "/tmp/vellum-test-doc", isDirectory: true)
    let inside = URL(fileURLWithPath: "images/pic.png", relativeTo: root).standardizedFileURL
    let outside = URL(fileURLWithPath: "../../etc/passwd", relativeTo: root).standardizedFileURL

    XCTAssertTrue(VellumSchemeHandler.isPathAllowed(inside, inside: root))
    XCTAssertFalse(VellumSchemeHandler.isPathAllowed(outside, inside: root))
  }

  func testPlantUMLDiskCachePersistsAcrossMemoryClear() async {
    let renderer = PlantUMLRenderer.shared
    await renderer.clearCache()

    let seq = "@startuml\nClient -> Server: DiskCache\n@enduml"
    let first = await renderer.render(source: seq, isDarkMode: false)
    XCTAssertNotNil(first.svg)
    XCTAssertFalse(first.fromCache)

    await renderer.clearMemoryCacheOnly()
    let second = await renderer.render(source: seq, isDarkMode: false)
    XCTAssertNotNil(second.svg)
    XCTAssertTrue(second.fromCache, "Expected SVG to be served from disk cache after memory clear")
  }

  func testGraphvizRendersDotToSVG() async {
    guard RuntimeLocator.findGraphvizDot() != nil else { return }
    let res = await GraphvizRenderer.shared.render(source: "digraph G { A -> B; }", isDarkMode: false)
    XCTAssertNil(res.errorMessage)
    XCTAssertTrue(res.svg?.contains("<svg") == true)
  }

  func testFolderNavigatorListsAndWrapsSiblings() throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("vellum-nav-\(UUID().uuidString)")
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: dir) }

    let a = dir.appendingPathComponent("01-alpha.md")
    let b = dir.appendingPathComponent("02-beta.md")
    let skip = dir.appendingPathComponent("ignored.bin")
    try Data("# Alpha".utf8).write(to: a)
    try Data("# Beta".utf8).write(to: b)
    try Data([0, 1, 2]).write(to: skip)

    let files = FolderNavigator.supportedFiles(in: dir)
    XCTAssertEqual(files.map(\.lastPathComponent), ["01-alpha.md", "02-beta.md"])

    let next = FolderNavigator.sibling(of: b, offset: 1)
    XCTAssertEqual(next?.url.lastPathComponent, "01-alpha.md")
    XCTAssertEqual(next?.total, 2)
  }

  func testQuickLookHTMLBuilderFormats() async {
    let mdHTML = await QuickLookHTMLBuilder.buildDocument(text: "---\ntitle: Hi\n---\n# Hello\n\n| A | B |\n| - | - |\n| 1 | 2 |", kind: .markdown, title: "test.md")
    XCTAssertTrue(mdHTML.contains("<h1>Hello</h1>"))
    XCTAssertTrue(mdHTML.contains("<table>"))

    let csvHTML = await QuickLookHTMLBuilder.buildDocument(text: "Name,Score\nAlice,99", kind: .csv, title: "s.csv")
    XCTAssertTrue(csvHTML.contains("<th>Name</th>"))
    XCTAssertTrue(csvHTML.contains("<td>99</td>"))

    let diffHTML = await QuickLookHTMLBuilder.buildDocument(text: "@@ -1 +1 @@\n-old\n+new", kind: .diff, title: "p.diff")
    XCTAssertTrue(diffHTML.contains("ql-diff-del"))
    XCTAssertTrue(diffHTML.contains("ql-diff-add"))

    let jsonlHTML = await QuickLookHTMLBuilder.buildDocument(text: "{\"role\":\"user\",\"content\":\"hi\"}", kind: .jsonl, title: "t.jsonl")
    XCTAssertTrue(jsonlHTML.contains("USER"))
    XCTAssertTrue(jsonlHTML.contains("ql-turn"))
  }

  func testQuickLookSanitizesSVGAndRendersTaskCheckboxes() async {
    let maliciousSVG = #"<svg width="10" height="10" onload="alert(1)"><script>evil()</script><circle cx="5" cy="5" r="4"/></svg>"#
    let svgHTML = await QuickLookHTMLBuilder.buildDocument(text: maliciousSVG, kind: .svg, title: "x.svg")
    XCTAssertFalse(svgHTML.lowercased().contains("<script"))
    XCTAssertFalse(svgHTML.lowercased().contains("onload="))
    XCTAssertTrue(svgHTML.contains("<circle"))

    let tasksMD = "- [x] Done item\n- [ ] Open item\nSee [Vellum](https://example.com)"
    let mdHTML = await QuickLookHTMLBuilder.buildDocument(text: tasksMD, kind: .markdown, title: "tasks.md")
    XCTAssertTrue(mdHTML.contains("type=\"checkbox\" disabled checked"))
    XCTAssertTrue(mdHTML.contains("type=\"checkbox\" disabled style="))
    XCTAssertTrue(mdHTML.contains("<a href=\"https://example.com\""))
  }
}
