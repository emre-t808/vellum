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
  }

  func testContentSniffingForUnknownExtensions() {
    let txt = URL(fileURLWithPath: "/tmp/unknown.txt")
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "<!DOCTYPE html><html><body>hi</body></html>"), .html)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "@startuml\nAlice -> Bob\n@enduml"), .uml)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "@startmindmap\n* Root\n@endmindmap"), .uml)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "flowchart LR\n  A --> B"), .mermaid)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "sequenceDiagram\n  A->>B: Ping"), .mermaid)
    XCTAssertEqual(DocumentKind.detect(url: txt, content: "# Regular heading\n\nSome prose."), .markdown)
  }

  func testSupportedExtensionHelper() {
    XCTAssertTrue(DocumentKind.isSupported(url: URL(fileURLWithPath: "/tmp/a.md")))
    XCTAssertTrue(DocumentKind.isSupported(url: URL(fileURLWithPath: "/tmp/b.puml")))
    XCTAssertFalse(DocumentKind.isSupported(url: URL(fileURLWithPath: "/tmp/c.pdf")))
  }
}
