import WebKit
import XCTest

@testable import Tolle

@MainActor final class TranslationImportTests: XCTestCase {
  private func document(_ id: String = "TEST") -> Data {
    Data(
      """
      {"schemaVersion":1,"translation":"\(id)","name":"Original Test Text","language":"en",
       "books":[{"id":"GEN","name":"Genesis","chapters":[{"chapter":1,"verses":[
       {"verse":1,"text":"An original first sample."},
       {"verse":3,"text":"An original third sample.","headings":["Hidden sample heading"]},
       {"verse":32,"text":"An original extra-numbered sample."}]}]}]}
      """.utf8)
  }
  private func temporaryRoot() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
  }
  func testBundledTranslationsLoadAndChapterPreviewCopies() async throws {
    let store = BibleStore()
    let catalog = try ScriptureResources.catalog()
    let initially = await store.loadedTranslations()
    XCTAssertTrue(initially.isEmpty)
    XCTAssertEqual(Set(catalog.missing.keys), ["KJV", "BSB"])
    for translation in BibleTranslation.allCases {
      let reference = BibleReference(
        bookID: "PSA",
        ranges: [BibleVerseRange(chapter: 23, startVerse: nil, endChapter: nil, endVerse: nil)])
      let passage = ScripturePassage(
        reference: reference, catalog: catalog, translation: translation, store: store)
      await passage.load()
      XCTAssertNil(passage.error)
      XCTAssertEqual(passage.visibleVerses.count, 5)
      passage.expanded = true
      XCTAssertEqual(passage.visibleVerses.count, 6)
      XCTAssertTrue(passage.copyText.hasSuffix("Psalms 23 (\(translation.rawValue))"))
    }
  }
  func testValidImportPersistsAndRestoresRegistryAndVerseNumbers() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let source = root.appendingPathComponent("selected.json")
    let original = document()
    try original.write(to: source)
    let directory = root.appendingPathComponent("user-data/Translations")
    let library = TranslationLibrary(directory: directory)
    let translation = try await library.importFile(source)
    XCTAssertEqual(translation.rawValue, "TEST")
    XCTAssertEqual(try Data(contentsOf: source), original)
    XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("TEST.json")), original)
    let restored = TranslationLibrary(directory: directory)
    await restored.loadImports()
    XCTAssertTrue(restored.available.contains(translation))
    let catalog = try XCTUnwrap(restored.catalog)
    XCTAssertTrue(catalog.books["GEN"]?.chapters["1"]?.contains(32) == true)
    XCTAssertFalse(
      catalog.available(
        translation, bookID: "GEN", address: BibleVerseAddress(chapter: 1, verse: 2)))
    let store = BibleStore(importedDirectory: directory)
    let reference = BibleReference(
      bookID: "GEN",
      ranges: [BibleVerseRange(chapter: 1, startVerse: 1, endChapter: 1, endVerse: 3)])
    let rows = try await store.passage(reference, translation: translation, catalog: catalog)
    XCTAssertEqual(rows.map(\.address.verse), [1, 2, 3])
    XCTAssertEqual(rows[0].text, "An original first sample.")
    XCTAssertNil(rows[1].text)
    XCTAssertEqual(rows[2].text, "An original third sample.")
    let loaded = await store.loadedTranslations()
    XCTAssertEqual(loaded, [translation])
  }
  func testInvalidImportExplainsPathAndLeavesNoFile() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let directory = root.appendingPathComponent("Translations")
    let library = TranslationLibrary(directory: directory)
    let source = root.appendingPathComponent("invalid.json")
    let malformed = String(decoding: document(), as: UTF8.self).replacingOccurrences(
      of: "\"verse\":3,", with: "\"verse\":0,")
    try Data(malformed.utf8).write(to: source)
    do {
      _ = try await library.importFile(source)
      XCTFail("Invalid verse must be rejected")
    } catch {
      XCTAssertTrue(error.localizedDescription.contains("books[0].chapters[0].verses[1].verse"))
      XCTAssertTrue(error.localizedDescription.contains("positive integer"))
    }
    XCTAssertEqual(library.available, [.kjv, .bsb])
    XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    let missing = String(decoding: document(), as: UTF8.self).replacingOccurrences(
      of: "\"language\":\"en\",", with: "")
    XCTAssertThrowsError(try TranslationDocument.validate(Data(missing.utf8))) { error in
      XCTAssertTrue(error.localizedDescription.contains("$.language"))
    }
  }
  func testValidationRejectsDuplicatesUnsafeIdentifiersAndWrongTypes() throws {
    let valid = String(decoding: document(), as: UTF8.self)
    for invalid in [
      valid.replacingOccurrences(of: "\"verse\":3", with: "\"verse\":1"),
      valid.replacingOccurrences(of: "\"chapter\":1", with: "\"chapter\":0"),
      valid.replacingOccurrences(of: "\"schemaVersion\":1", with: "\"schemaVersion\":2"),
      valid.replacingOccurrences(of: "\"GEN\"", with: "\"UNKNOWN\""),
      valid.replacingOccurrences(of: "\"TEST\"", with: "\"../../escape\""),
      valid.replacingOccurrences(of: "\"verse\":1", with: "\"verse\":\"one\""),
      valid.replacingOccurrences(of: "An original first sample.", with: " "),
      "{invalid JSON",
    ] { XCTAssertThrowsError(try TranslationDocument.validate(Data(invalid.utf8))) }
  }
  func testDuplicateAndBundledIdentifiersCannotOverwriteData() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let directory = root.appendingPathComponent("Translations")
    let library = TranslationLibrary(directory: directory)
    let source = root.appendingPathComponent("source.json")
    try document().write(to: source)
    _ = try await library.importFile(source)
    let before = try Data(contentsOf: directory.appendingPathComponent("TEST.json"))
    do {
      _ = try await library.importFile(source)
      XCTFail("Duplicate import accepted")
    } catch { XCTAssertTrue(error.localizedDescription.contains("already installed")) }
    XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("TEST.json")), before)
    try document("KJV").write(to: source)
    do {
      _ = try await library.importFile(source)
      XCTFail("Bundled override accepted")
    } catch { XCTAssertTrue(error.localizedDescription.contains("already installed")) }
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: directory.appendingPathComponent("KJV.json").path))
  }
  func testCorruptSavedImportIsReportedWithoutBreakingBundledTexts() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    try Data("{}".utf8).write(to: root.appendingPathComponent("TEST.json"))
    let library = TranslationLibrary(directory: root)
    await library.loadImports()
    XCTAssertEqual(library.available, [.kjv, .bsb])
    XCTAssertTrue(library.error?.contains("schemaVersion") == true)
    XCTAssertNotNil(library.catalog?.books["GEN"])
  }

  func testImportedVerseIndexUpdatesAnExistingReaderWithoutChangingText() async throws {
    let root = try temporaryRoot()
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/Scripture.epub")
    let oldEnabled = ScripturePreferences.shared.linkReferences
    ScripturePreferences.shared.linkReferences = true
    defer { ScripturePreferences.shared.linkReferences = oldEnabled }
    let session = ReaderSession(
      book: try EPUBParser.parse(Data(contentsOf: fixture)),
      store: StateStore(directory: root.appendingPathComponent("state")))
    let web = ReaderWebView.makeWebView(
      session: session, coordinator: ReaderWebView.Coordinator(session))
    web.frame = NSRect(x: 0, y: 0, width: 760, height: 860)
    defer {
      session.close()
      web.configuration.userContentController.removeScriptMessageHandler(
        forName: "reader", contentWorld: .defaultClient)
    }
    for _ in 0..<100 {
      if session.ready { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertTrue(session.ready)
    _ = try await web.callAsyncJavaScript(
      "const p=document.createElement('p');p.id='new-reference';p.textContent='Gen 1:32';document.getElementById('reader-content').append(p);",
      arguments: [:], in: nil, contentWorld: .defaultClient)
    let source = root.appendingPathComponent("selected.json")
    try document().write(to: source)
    let library = TranslationLibrary(directory: root.appendingPathComponent("Translations"))
    _ = try await library.importFile(source)
    ScriptureScripts.refresh(web, catalog: try XCTUnwrap(library.catalog))
    let result =
      try await web.callAsyncJavaScript(
        "return {count:document.querySelectorAll('#new-reference [data-tolle-scripture]').length,text:document.getElementById('new-reference').textContent}",
        arguments: [:], in: nil, contentWorld: .defaultClient) as? [String: Any]
    XCTAssertEqual(result?["count"] as? Int, 1)
    XCTAssertEqual(result?["text"] as? String, "Gen 1:32")
    XCTAssertNil(BibleTranslation(rawValue: "TEST\n"))
  }
}
