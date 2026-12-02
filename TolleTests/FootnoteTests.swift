import XCTest

@testable import Tolle

final class FootnoteTests: XCTestCase {
  func testDetection() {
    XCTAssertTrue(
      FootnoteDetector.isNote(
        linkType: "noteref", targetType: "", superscript: false, label: "1", path: "c.xhtml"))
    XCTAssertTrue(
      FootnoteDetector.isNote(
        linkType: "", targetType: "doc-endnote", superscript: false, label: "1", path: "c.xhtml"))
    XCTAssertTrue(
      FootnoteDetector.isNote(
        linkType: "", targetType: "", superscript: true, label: "23", path: "endnotes.xhtml"))
    XCTAssertTrue(
      FootnoteDetector.isNote(
        linkType: "", targetType: "", superscript: false, label: "[1]", path: "c.xhtml",
        targetClass: "footnote"))
    XCTAssertFalse(
      FootnoteDetector.isNote(
        linkType: "", targetType: "", superscript: false, label: "Next chapter", path: "c.xhtml"))
    XCTAssertTrue(FootnoteDetector.isShortMarker("[12]"))
    XCTAssertTrue(FootnoteDetector.isShortMarker("†"))
    XCTAssertFalse(FootnoteDetector.isShortMarker("See Chapter 2"))
  }
  func testExtractionRemovesBacklink() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/MixedScripts.epub")
    let b = try EPUBParser.parse(Data(contentsOf: url))
    let note = FootnoteDetector.extract(
      book: b, path: "OEBPS/notes.xhtml", fragment: "n1", linkType: "noteref", superscript: true,
      label: "1")
    XCTAssertTrue(note?.text.contains("λόγος") == true)
    XCTAssertFalse(note?.text.contains("↩") == true)
  }
  func testLegacyNumberedFileAndAnchorBacklink() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/LegacyNotes.epub")
    let book = try EPUBParser.parse(Data(contentsOf: url))
    let note = FootnoteDetector.extract(
      book: book, path: "OEBPS/part0020.html", fragment: "FTN-799", linkType: "",
      superscript: true, label: "799", sourcePath: "OEBPS/chapter.xhtml",
      sourceFragment: "Ref-FTN-799")
    XCTAssertEqual(note?.text, "The complete original note, including its explanation.")
    XCTAssertNil(
      FootnoteDetector.extract(
        book: book, path: "OEBPS/part0020.html", fragment: "FTN-799", linkType: "",
        superscript: false, label: "A regular cross-reference", sourcePath: "OEBPS/chapter.xhtml",
        sourceFragment: "Ref-FTN-799"))
  }

}
