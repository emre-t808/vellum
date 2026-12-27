import XCTest
@testable import Vellum

@MainActor
final class UpdateControllerTests: XCTestCase {
  func testConfigurationValidation() {
    let validFeed = "https://github.com/emre-t808/vellum/releases/latest/download/appcast.xml"
    let validKey = "dGVzdC1lZDI1NTE5LXB1YmxpYy1rZXktMTIzNDU2Nzg="

    XCTAssertTrue(UpdateController.isValidConfiguration(publicKey: validKey, feedURLString: validFeed))
    XCTAssertTrue(UpdateController.isValidConfiguration(publicKey: "  \(validKey)  ", feedURLString: "  \(validFeed)  "))

    // Missing or placeholder public key
    XCTAssertFalse(UpdateController.isValidConfiguration(publicKey: nil, feedURLString: validFeed))
    XCTAssertFalse(UpdateController.isValidConfiguration(publicKey: "", feedURLString: validFeed))
    XCTAssertFalse(UpdateController.isValidConfiguration(publicKey: "   ", feedURLString: validFeed))
    XCTAssertFalse(UpdateController.isValidConfiguration(publicKey: "REPLACE_WITH_KEY", feedURLString: validFeed))

    // Invalid or insecure feed URL
    XCTAssertFalse(UpdateController.isValidConfiguration(publicKey: validKey, feedURLString: nil))
    XCTAssertFalse(UpdateController.isValidConfiguration(publicKey: validKey, feedURLString: ""))
    XCTAssertFalse(UpdateController.isValidConfiguration(publicKey: validKey, feedURLString: "http://example.com/appcast.xml"))
    XCTAssertFalse(UpdateController.isValidConfiguration(publicKey: validKey, feedURLString: "https://"))
    XCTAssertFalse(UpdateController.isValidConfiguration(publicKey: validKey, feedURLString: "not a url"))
  }

  func testSharedControllerSafeInXCTest() {
    let controller = UpdateController.shared
    XCTAssertFalse(controller.canCheckForUpdates)
  }
}
