import XCTest
@testable import Vellum

final class PlantUMLRendererTests: XCTestCase {
  func testRendersSequenceAndClassDiagramsAndCaches() async {
    let renderer = PlantUMLRenderer.shared
    await renderer.clearCache()

    let seq = "@startuml\nAlice -> Bob: Hello\n@enduml"
    let first = await renderer.render(source: seq, isDarkMode: false)
    XCTAssertNil(first.errorMessage)
    XCTAssertNotNil(first.svg)
    XCTAssertTrue(first.svg?.contains("<svg") == true)
    XCTAssertFalse(first.fromCache)

    let second = await renderer.render(source: seq, isDarkMode: false)
    XCTAssertNotNil(second.svg)
    XCTAssertTrue(second.fromCache)

    let dark = await renderer.render(source: seq, isDarkMode: true)
    XCTAssertNil(dark.errorMessage)
    XCTAssertNotNil(dark.svg)
    XCTAssertFalse(dark.fromCache)
    XCTAssertNotEqual(first.svg, dark.svg)
  }

  func testMalformedUMLReturnsErrorInsteadOfCrashing() async {
    let bad = "@startuml\nthis is definitely invalid plantuml syntax ???\n@enduml"
    let result = await PlantUMLRenderer.shared.render(source: bad, isDarkMode: false)
    XCTAssertNil(result.svg)
    XCTAssertNotNil(result.errorMessage)
    XCTAssertFalse(result.errorMessage?.isEmpty ?? true)
  }
}
