import XCTest
@testable import Vellum

final class MarkdownPreprocessorTests: XCTestCase {
  func testExtractsFrontmatterWithoutAffectingHorizontalRule() {
    let raw = """
    ---
    title: "Architecture Spec"
    author: Emre
    ---

    # Heading

    ---

    Paragraph after rule.
    """

    let result = MarkdownPreprocessor.preprocess(raw)
    XCTAssertEqual(result.frontmatter.count, 2)
    XCTAssertEqual(result.frontmatter[0].key, "title")
    XCTAssertEqual(result.frontmatter[0].value, "Architecture Spec")
    XCTAssertEqual(result.frontmatter[1].key, "author")
    XCTAssertEqual(result.frontmatter[1].value, "Emre")
    XCTAssertTrue(result.markdownBody.contains("# Heading"))
    XCTAssertTrue(result.markdownBody.contains("\n---\n"))
  }

  func testExtractsUMLDotAndD2FencesAndPreservesMermaidFences() {
    let raw = """
    # Doc

    ```mermaid
    flowchart LR
      A --> B
    ```

    ```plantuml
    @startuml
    Alice -> Bob: Hi
    @enduml
    ```

    ~~~uml
    class Foo
    class Bar
    Foo --> Bar
    ~~~

    ```puml
    Bob -> Carol: Yo
    ```

    ```dot
    digraph G { A -> B; }
    ```

    ```d2
    x -> y
    ```
    """

    let result = MarkdownPreprocessor.preprocess(raw)
    XCTAssertEqual(result.umlBlocks.count, 3)
    XCTAssertEqual(result.dotBlocks.count, 1)
    XCTAssertEqual(result.d2Blocks.count, 1)
    XCTAssertEqual(result.umlBlocks[0].language, "plantuml")
    XCTAssertEqual(result.umlBlocks[1].language, "uml")
    XCTAssertEqual(result.umlBlocks[2].language, "puml")
    XCTAssertTrue(result.markdownBody.contains("```mermaid"))
    XCTAssertTrue(result.markdownBody.contains("data-uml-id=\"uml-0\""))
    XCTAssertTrue(result.markdownBody.contains("data-dot-id=\"dot-0\""))
    XCTAssertTrue(result.markdownBody.contains("data-d2-id=\"d2-0\""))
    XCTAssertFalse(result.markdownBody.contains("Alice -> Bob: Hi"))
  }

  func testNestedFenceDoesNotTerminateOuterUMLBlockEarly() {
    let raw = """
    ````plantuml
    @startuml
    note right: ```not a closing fence```
    Alice -> Bob
    @enduml
    ````
    """

    let result = MarkdownPreprocessor.preprocess(raw)
    XCTAssertEqual(result.umlBlocks.count, 1)
    XCTAssertTrue(result.umlBlocks[0].source.contains("Alice -> Bob"))
  }

  func testToggleTaskCheckboxIgnoresCodeFences() {
    let raw = """
    # Tasks

    ```md
    - [ ] Not a real task
    ```

    - [ ] First task
    - [x] Second task
    """

    let toggledFirst = MarkdownPreprocessor.toggleTaskCheckbox(in: raw, taskIndex: 0)
    XCTAssertNotNil(toggledFirst)
    XCTAssertTrue(toggledFirst?.contains("- [ ] Not a real task") == true)
    XCTAssertTrue(toggledFirst?.contains("- [x] First task") == true)

    let toggledSecond = MarkdownPreprocessor.toggleTaskCheckbox(in: raw, taskIndex: 1)
    XCTAssertTrue(toggledSecond?.contains("- [ ] Second task") == true)
  }
}
