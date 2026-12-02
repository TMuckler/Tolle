import XCTest

@testable import Tolle

final class SearchTests: XCTestCase {
  func testScriptsAndAccents() {
    let text = FoldedText("Theos Ĕlōhîm Ἐν ἀρχῇ ἦν ὁ λόγος. בְּרֵאשִׁית אֱלֹהִים")
    for query in ["theos", "Elohim", "λογος", "אלהים", "בראשית"] {
      XCTAssertEqual(text.matches(query, spine: 0).count, 1, query)
    }
    XCTAssertTrue(text.matches("logos", spine: 0).isEmpty)
    let hit = text.matches("λογος", spine: 0)[0]
    XCTAssertEqual((text.original as NSString).substring(from: hit.offset).prefix(5), "λόγος")
  }
  func testGreekCaseFolding() {
    XCTAssertEqual(FoldedText("ΛΌΓΟΣ λόγος").matches("λογος", spine: 0).count, 2)
    XCTAssertEqual(FoldedText("Straße").matches("strasse", spine: 0).count, 1)
  }
  func testDecomposedAndUTF16Offsets() {
    let text = FoldedText("📖 e\u{301} λόγος λόγος")
    let hits = text.matches("λογος", spine: 2)
    XCTAssertEqual(hits.count, 2)
    XCTAssertEqual(hits.first?.offset, 6)
  }
  func testLargeIndexQuery() {
    let text = FoldedText(String(repeating: "The Word made flesh. ", count: 80000) + "UniqueMarker")
    let start = Date()
    XCTAssertEqual(text.matches("uniquemarker", spine: 0).count, 1)
    XCTAssertLessThan(Date().timeIntervalSince(start), 1)
  }
}
