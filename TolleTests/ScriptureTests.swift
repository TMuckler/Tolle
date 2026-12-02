import JavaScriptCore
import XCTest

@testable import Tolle

@MainActor final class ScriptureFinderTests: XCTestCase {
  private var context: JSContext!
  private var finder: JSValue!
  private var books: [[String: Any]] = []
  private func json(_ name: String) throws -> [String: Any] {
    let data = try Data(
      contentsOf: ScriptureResources.directory.appendingPathComponent(name + ".json"))
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
  }
  private func prepare() throws {
    context = JSContext()
    context.exceptionHandler = { _, error in
      XCTFail("JavaScript exception: \(error?.toString() ?? "unknown")")
    }
    let script = try String(
      contentsOf: XCTUnwrap(Bundle.main.url(forResource: "scripture-matcher", withExtension: "js")),
      encoding: .utf8)
    context.evaluateScript(script)
    let catalog = try json("BibleBooks")
    books = try XCTUnwrap(catalog["books"] as? [[String: Any]])
    finder = context.objectForKeyedSubscript("ScriptureReferenceFinder").invokeMethod(
      "create",
      withArguments: [catalog, try json("BibleVerseIndex"), try json("ScriptureWordCollisions")])
  }
  private func matches(_ text: String) throws -> [[String: Any]] {
    try XCTUnwrap(finder.invokeMethod("find", withArguments: [text]).toArray() as? [[String: Any]])
  }
  private func references(_ text: String) throws -> [BibleReference] {
    try matches(text).map { match in
      try JSONDecoder().decode(
        BibleReference.self,
        from: JSONSerialization.data(withJSONObject: XCTUnwrap(match["reference"])))
    }
  }
  func testEveryCatalogAliasAndTrailingPeriod() throws {
    try prepare()
    var count = 0
    for book in books {
      let id = try XCTUnwrap(book["id"] as? String)
      let aliases = try XCTUnwrap(book["aliases"] as? [String])
      for alias in aliases {
        XCTAssertEqual(try references(alias + " 1:1").first?.bookID, id, alias)
        XCTAssertEqual(try references(alias + ". 1:1").first?.bookID, id, alias)
        count += 1
      }
    }
    XCTAssertGreaterThan(count, 500)
  }
  func testCaseSpacingPunctuationAndOrdinals() throws {
    try prepare()
    for alias in ["Gen", "gEn", "GEN", "G.e.n.", "G e n", "G-e-n"] {
      XCTAssertEqual(try references(alias + "1:1").first?.bookID, "GEN", alias)
    }
    for alias in ["1Cor", "1 Cor", "I Cor", "First Cor", "1st Cor", "FirstCor", "1.Cor"] {
      XCTAssertEqual(try references(alias + "1:1").first?.bookID, "1CO", alias)
    }
    XCTAssertEqual(try references("II Tim 1:1").first?.bookID, "2TI")
    XCTAssertEqual(try references("Third John 1:1").first?.bookID, "3JN")
    XCTAssertTrue(
      try references("IICor 1:1").isEmpty, "The catalog requires whitespace after Roman ordinals")
  }
  func testRangesAndCrossChapter() throws {
    try prepare()
    for text in ["Gen 1:1-3", "Gen 1:1–3"] {
      let range = try XCTUnwrap(references(text).first?.ranges.first)
      XCTAssertEqual(range.startVerse, 1)
      XCTAssertEqual(range.endVerse, 3)
    }
    let range = try XCTUnwrap(references("John 3:16–4:2").first?.ranges.first)
    XCTAssertEqual(range.chapter, 3)
    XCTAssertEqual(range.endChapter, 4)
    XCTAssertEqual(range.endVerse, 2)
    for invalid in [
      "Gen 1:999", "Gen 1:1–999", "John 3:16–99:2", "Gen 0:1", "Gen 99", "Gen 1:3-1", "xGen 1:1",
      "Gen 1:1foo",
    ] { XCTAssertTrue(try references(invalid).isEmpty, invalid) }
  }
  func testListsAndRelativeVerses() throws {
    try prepare()
    let chapters = try XCTUnwrap(references("Rom 3:23; 6:23; 8:1").first?.ranges)
    XCTAssertEqual(chapters.map(\.chapter), [3, 6, 8])
    XCTAssertEqual(chapters.compactMap(\.startVerse), [23, 23, 1])
    let verses = try XCTUnwrap(references("Rom 8:1, 4, 28").first?.ranges)
    XCTAssertEqual(verses.map(\.chapter), [8, 8, 8])
    XCTAssertEqual(verses.compactMap(\.startVerse), [1, 4, 28])
    let inherited = try references("Rom 8:1 (vv. 5–7)")
    XCTAssertEqual(inherited.count, 2)
    XCTAssertEqual(inherited.last?.bookID, "ROM")
    XCTAssertEqual(inherited.last?.ranges.first?.chapter, 8)
    XCTAssertEqual(inherited.last?.ranges.first?.endVerse, 7)
    XCTAssertEqual(try references("Rom 8:1 (v. 4)").count, 2)
    XCTAssertTrue(try references("(vv. 5–7)").isEmpty)
    XCTAssertEqual(try references("Rom 8:1 is quoted here. (vv. 5–7)").count, 1)
    let numberedAfterComma = try references("Rom 8:1, 1 Cor 13:4")
    XCTAssertEqual(numberedAfterComma.map(\.bookID), ["ROM", "1CO"])
    let relativeBeforeNumbered = try references("Rom 8:1, v. 5, 1 John 3:16")
    XCTAssertEqual(relativeBeforeNumbered.map(\.bookID), ["ROM", "ROM", "1JN"])
  }
  func testChapterOnlyAndWordCollisions() throws {
    try prepare()
    for text in ["Genesis 3", "Gen 3", "Ps 23", "Psalm 23", "Psalms 23", "1 Corinthians 13"] {
      XCTAssertTrue(try XCTUnwrap(references(text).first).isChapterOnly, text)
    }
    for text in [
      "Mark my words", "this is 5", "Mark 5", "Job 3", "Song 2", "Co 3", "Ge 3", "i s 1:1",
      "i p 1:1", "mark 3:16", "acts 8:37",
    ] { XCTAssertTrue(try references(text).isEmpty, text) }
    let rules = try json("ScriptureWordCollisions")
    let collisions = try XCTUnwrap(rules["requireCapitalAndChapterVerse"] as? [String])
    for alias in collisions {
      XCTAssertEqual(try references(alias + " 1:1").count, 1, alias)
      XCTAssertTrue(try references(alias.lowercased() + " 1:1").isEmpty, alias)
      XCTAssertTrue(try references(alias + " 1").isEmpty, alias)
    }
    XCTAssertEqual(try references("I S 1:1").first?.bookID, "1SA")
  }
  func testVerseReferenceAndUTF16Offsets() throws {
    try prepare()
    XCTAssertEqual(try references("Matt 17:21").first?.bookID, "MAT")
    let text = "📖 See John 3:16."
    let hit = try XCTUnwrap(matches(text).first)
    XCTAssertEqual(hit["start"] as? Int, 7)
    XCTAssertEqual(
      (text as NSString).substring(
        with: NSRange(
          location: hit["start"] as! Int, length: (hit["end"] as! Int) - (hit["start"] as! Int))),
      "John 3:16")
  }
}
