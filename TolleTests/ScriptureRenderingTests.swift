import WebKit
import XCTest

@testable import Tolle

@MainActor final class ScriptureRenderingTests: XCTestCase {
  func testDecorationHoverPinExistingLinkAndDisablePreserveBookText() async throws {
    let preferences = ScripturePreferences.shared
    let previous = preferences.linkReferences
    let translation = preferences.defaultTranslation
    preferences.linkReferences = true
    preferences.defaultTranslation = .kjv
    defer {
      preferences.linkReferences = previous
      preferences.defaultTranslation = translation
    }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/Scripture.epub")
    let book = try EPUBParser.parse(Data(contentsOf: url))
    let original = try book.archive.read(book.spine[0].path)
    let session = ReaderSession(book: book, store: StateStore(directory: directory))
    let web = ReaderWebView.makeWebView(
      session: session, coordinator: ReaderWebView.Coordinator(session))
    web.frame = NSRect(x: 0, y: 0, width: 850, height: 800)
    let window = NSWindow(
      contentRect: web.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.title = "Scripture Reading Test"
    window.contentView = web
    window.makeKeyAndOrderFront(nil)
    defer {
      session.close()
      web.configuration.userContentController.removeScriptMessageHandler(
        forName: "reader", contentWorld: .defaultClient)
      window.orderOut(nil)
    }
    for _ in 0..<100 {
      if session.ready { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertTrue(session.ready)
    XCTAssertTrue(ScriptureScripts.available)
    let initialText =
      try await web.callAsyncJavaScript(
        "return document.getElementById('reader-content').textContent", arguments: [:], in: nil,
        contentWorld: .defaultClient) as? String
    let count =
      try await web.callAsyncJavaScript(
        "return scriptureLinks.count()", arguments: [:], in: nil, contentWorld: .defaultClient)
      as? Int
    XCTAssertEqual(count, 9)
    let formatted =
      try await web.callAsyncJavaScript(
        "return document.querySelector('#formatted strong').textContent", arguments: [:], in: nil,
        contentWorld: .defaultClient) as? String
    XCTAssertEqual(formatted, "Romans", "Inline publisher formatting must survive decoration")
    let beginning = session.locator
    _ = try await web.callAsyncJavaScript(
      "document.querySelector('#simple [data-tolle-scripture]').dispatchEvent(new PointerEvent('pointerover',{bubbles:true}))",
      arguments: [:], in: nil, contentWorld: .defaultClient)
    try await Task.sleep(for: .milliseconds(240))
    XCTAssertFalse(session.scripture.isShown)
    for _ in 0..<30 {
      if session.scripture.isShown { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertTrue(session.scripture.isShown)
    XCTAssertFalse(session.scripture.isPinned)
    _ = try await web.callAsyncJavaScript(
      "document.querySelector('#simple [data-tolle-scripture]').click()", arguments: [:], in: nil,
      contentWorld: .defaultClient)
    try await Task.sleep(for: .milliseconds(80))
    XCTAssertTrue(session.scripture.isPinned)
    session.scripture.scheduleDismiss()
    try await Task.sleep(for: .milliseconds(280))
    XCTAssertTrue(session.scripture.isShown)
    session.escape()
    XCTAssertFalse(session.scripture.isShown)
    _ = try await web.callAsyncJavaScript(
      "document.querySelector('#linked [data-tolle-scripture]').click()", arguments: [:], in: nil,
      contentWorld: .defaultClient)
    try await Task.sleep(for: .milliseconds(120))
    XCTAssertEqual(session.scripture.passage?.reference.bookID, "MAT")
    XCTAssertNil(
      session.footnotes.currentNote, "Scripture takes priority over the publisher's linked note")
    XCTAssertEqual(session.locator, beginning)
    session.scripture.close()
    preferences.linkReferences = false
    session.configure()
    let after =
      try await web.callAsyncJavaScript(
        "return {text:document.getElementById('reader-content').textContent,count:scriptureLinks.count(),tabIndex:document.querySelector('#linked a').getAttribute('tabindex')}",
        arguments: [:], in: nil, contentWorld: .defaultClient) as? [String: Any]
    XCTAssertEqual(after?["text"] as? String, initialText)
    XCTAssertEqual(after?["count"] as? Int, 0)
    XCTAssertTrue(after?["tabIndex"] is NSNull)
    XCTAssertEqual(
      try book.archive.read(book.spine[0].path), original, "Only the display DOM may change")
    _ = try await web.callAsyncJavaScript(
      "document.querySelector('#linked a').click()", arguments: [:], in: nil,
      contentWorld: .defaultClient)
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertNotNil(session.footnotes.currentNote)
  }
}
