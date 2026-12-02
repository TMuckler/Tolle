import XCTest

@testable import Tolle

final class SmokeTests: XCTestCase {
  func testEPUBType() {
    XCTAssertEqual(EPUBDocument.readableContentTypes.first?.identifier, "org.idpf.epub-container")
  }
}
