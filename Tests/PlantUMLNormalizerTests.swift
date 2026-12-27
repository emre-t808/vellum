import XCTest
@testable import Vellum

final class PlantUMLNormalizerTests: XCTestCase {
  func testWrapsBareUMLSnippet() {
    let normalized = PlantUMLNormalizer.normalize("Alice -> Bob: Hello", useSmetana: false)
    XCTAssertEqual(normalized, "@startuml\nAlice -> Bob: Hello\n@enduml")
  }

  func testPreservesExistingStartDirective() {
    let source = "@startmindmap\n* Root\n** Branch\n@endmindmap"
    let normalized = PlantUMLNormalizer.normalize(source, useSmetana: false)
    XCTAssertEqual(normalized, source)
  }

  func testInjectsSmetanaPragmaWithoutDuplicating() {
    let withoutPragma = PlantUMLNormalizer.normalize("class A\nclass B\nA --> B", useSmetana: true)
    XCTAssertTrue(withoutPragma.hasPrefix("@startuml\n!pragma layout smetana\nclass A"))

    let withPragma = "@startuml\n!pragma layout graphviz\nclass A\n@enduml"
    let unchanged = PlantUMLNormalizer.normalize(withPragma, useSmetana: true)
    XCTAssertEqual(unchanged, withPragma)
  }
}
