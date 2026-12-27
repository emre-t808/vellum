import XCTest
@testable import Vellum

final class DocumentKindTests: XCTestCase {
  func testExtensionMapping() {
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/notes.md")), .markdown)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/readme.MARKDOWN")), .markdown)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/page.html")), .html)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/index.htm")), .html)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/flow.mmd")), .mermaid)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/arch.mermaid")), .mermaid)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/seq.puml")), .uml)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/cls.plantuml")), .uml)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/model.uml")), .uml)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/diagram.wsd")), .uml)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/exp.ipynb")), .ipynb)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/data.json")), .json)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/trace.jsonl")), .jsonl)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/log.ndjson")), .jsonl)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/metrics.csv")), .csv)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/metrics.tsv")), .csv)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/fix.diff")), .diff)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/fix.patch")), .diff)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/icon.svg")), .svg)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/graph.dot")), .graphviz)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/graph.gv")), .graphviz)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/arch.d2")), .d2)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/chart.vl.json")), .vegalite)
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/chart.vg.json")), .vegalite)
  }

  func testJSONSpecializationByContent() {
    let vega = #"{"$schema":"https://vega.github.io/schema/vega-lite/v5.json","mark":"bar"}"#
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/chart.json"), content: vega), .vegalite)

    let ipynb = #"{"nbformat":4,"nbformat_minor":5,"cells":[]}"#
    XCTAssertEqual(DocumentKind.detect(url: URL(fileURLWithPath: "/tmp/nb.json"), content: ipynb), .ipynb)
  }

  func testContentSniffingForUnknownExtensions() {
    let txt = URL(fileURLWithPath: "/tmp/unknown.txt")
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "<!DOCTYPE html><html><body>hi</body></html>"), .html)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "<svg viewBox='0 0 10 10'></svg>"), .svg)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "@startuml\nAlice -> Bob\n@enduml"), .uml)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "@startmindmap\n* Root\n@endmindmap"), .uml)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "flowchart LR\n  A --> B"), .mermaid)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "sequenceDiagram\n  A->>B: Ping"), .mermaid)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "diff --git a/a.txt b/a.txt\n--- a/a.txt\n+++ b/a.txt\n@@ -1 +1 @@\n-a\n+b"), .diff)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "{\"a\":1}\n{\"a\":2}"), .jsonl)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "{\"hello\":\"world\"}"), .json)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "digraph G {\n  A -> B;\n}"), .graphviz)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "a,b,c\n1,2,3\n4,5,6"), .csv)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "# Regular heading\n\nSome prose."), .markdown)
  }

  func testSupportedExtensionHelper() {
    XCTAssertTrue(DocumentKind.isSupported(url: URL(fileURLWithPath: "/tmp/a.md")))
    XCTAssertTrue(DocumentKind.isSupported(url: URL(fileURLWithPath: "/tmp/b.puml")))
    XCTAssertTrue(DocumentKind.isSupported(url: URL(fileURLWithPath: "/tmp/c.ipynb")))
    XCTAssertTrue(DocumentKind.isSupported(url: URL(fileURLWithPath: "/tmp/d.vl.json")))
    XCTAssertFalse(DocumentKind.isSupported(url: URL(fileURLWithPath: "/tmp/e.pdf")))
  }
}
