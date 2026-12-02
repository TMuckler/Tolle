import XCTest

@testable import Tolle

final class ParserTests: XCTestCase {
  var directory: URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("TestBooks")
  }
  func book(_ name: String) throws -> Book {
    try EPUBParser.parse(Data(contentsOf: directory.appendingPathComponent(name + ".epub")))
  }
  func testEPUB3NestedTOCAndMetadata() throws {
    let b = try book("MixedScripts")
    XCTAssertEqual(b.spine.count, 2)
    XCTAssertEqual(b.title, "Reader specimen")
    XCTAssertEqual(b.toc.first?.children.count, 1)
    XCTAssertTrue(
      String(data: try b.archive.read(b.spine[0].path), encoding: .utf8)!.contains("λόγος"))
  }
  func testEPUB2NCX() throws {
    XCTAssertEqual(try book("EPUB2").toc.first?.title, "EPUB 2 specimen")
  }
  func testMissingTOCFallsBack() throws { XCTAssertEqual(try book("MissingTOC").toc.count, 2) }
  func testFixedAndBrokenRejected() {
    XCTAssertThrowsError(try book("FixedLayout"))
    XCTAssertThrowsError(try book("Broken"))
  }
  func testPathSafety() throws {
    XCTAssertEqual(
      try BookPath.resolve("../images/a.png", relativeTo: "EPUB/text/c.xhtml"), "EPUB/images/a.png")
    for p in ["../secret", "/etc/passwd", "%2e%2e/secret", "https://example.org/a", "a\\b"] {
      XCTAssertThrowsError(try BookPath.resolve(p))
    }
  }
  func testObfuscatedFonts() throws {
    let expected = Data((0..<2048).map { UInt8($0 % 256) })
    for name in ["IDPFFont", "AdobeFont"] {
      XCTAssertEqual(try book(name).archive.read("OEBPS/font.otf"), expected)
    }
  }
  func testDRMAndNonFontEncryption() {
    for name in ["Protected", "Rights", "EncryptedChapter"] { XCTAssertThrowsError(try book(name)) }
  }
  func testLiteralPercentAndFragmentPaths() throws {
    XCTAssertEqual(try BookPath.resolve("font%25.otf"), "font%.otf")
    XCTAssertEqual(try BookPath.validate("font%.otf"), "font%.otf")
    XCTAssertEqual(
      try BookPath.resolve("#note", relativeTo: "EPUB/notes.xhtml"), "EPUB/notes.xhtml")
  }
  func testXMLTreeDepthLimitBlocksTolerantFallback() {
    let deep =
      String(repeating: "<div>", count: 140) + "body" + String(repeating: "</div>", count: 140)
    let tree = XMLTree.parse(Data(deep.utf8), tolerantHTML: true)
    XCTAssertFalse(tree.value.contains("body"))
  }
}
