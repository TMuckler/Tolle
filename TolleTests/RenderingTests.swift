import WebKit
import XCTest
import zlib

@testable import Tolle

@MainActor final class RenderingTests: XCTestCase {
  func testReaderInteractionsAndPassageRestoration() async throws {
    let oldLayout = Appearance.shared.layout
    Appearance.shared.layout = .auto
    defer { Appearance.shared.layout = oldLayout }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/MixedScripts.epub")
    let session = ReaderSession(
      book: try EPUBParser.parse(Data(contentsOf: url)), store: StateStore(directory: directory))
    let bridge = ReaderWebView(session: session)
    let web = ReaderWebView.makeWebView(session: session, coordinator: bridge.makeCoordinator())
    web.frame = NSRect(x: 0, y: 0, width: 800, height: 700)
    let window = NSWindow(
      contentRect: web.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = web
    defer {
      session.close()
      web.configuration.userContentController.removeScriptMessageHandler(
        forName: "reader", contentWorld: .defaultClient)
      window.orderOut(nil)
    }
    for _ in 0..<100 {
      if session.ready && session.pageCount > 1 { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertTrue(session.ready, "The real reader script must render and signal readiness")
    XCTAssertGreaterThan(session.pageCount, 1)
    let beginning = session.locator
    _ = try await web.callAsyncJavaScript(
      "document.querySelector('a').click()", arguments: [:], in: nil, contentWorld: .defaultClient)
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertTrue(session.footnotes.currentNote?.text.contains("λόγος") == true)
    XCTAssertEqual(session.locator, beginning, "Reading a footnote must leave the page in place")
    session.footnotes.close()
    _ = try await web.callAsyncJavaScript(
      "document.querySelector('img').click()", arguments: [:], in: nil, contentWorld: .defaultClient
    )
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertNotNil(session.image)
    session.image = nil
    await session.searchIndex.build(session.book)
    let hits = await session.searchIndex.search("λογος")
    XCTAssertFalse(hits.isEmpty)
    session.searchQuery = "λογος"
    session.searchHits = hits
    if let hit = hits.first { session.jumpToHit(hit) }
    try await Task.sleep(for: .milliseconds(150))
    _ = try await web.callAsyncJavaScript(
      "reader.highlight(query)", arguments: ["query": "λογος"], in: nil,
      contentWorld: .defaultClient)
    let highlights = try await web.callAsyncJavaScript(
      "return CSS.highlights.get('reader-search')?.size || 0", arguments: [:], in: nil,
      contentWorld: .defaultClient)
    XCTAssertGreaterThan(highlights as? Int ?? 0, 0)
    session.clearSearch()
    session.jump(Locator(progression: 0.5))
    try await Task.sleep(for: .milliseconds(150))
    let before = session.locator.progression
    XCTAssertEqual(before, 0.5, accuracy: 0.000001)
    web.frame.size.width = 1150
    for _ in 0..<30 {
      if session.columns == 2 { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertEqual(session.columns, 2)
    XCTAssertEqual(session.locator.progression, before, accuracy: 0.000001)
    let savedSize = Appearance.shared.size
    Appearance.shared.size = 24
    session.configure()
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertEqual(session.locator.progression, before, accuracy: 0.000001)
    Appearance.shared.size = savedSize
    session.configure()
    session.toggleBookmark()
    XCTAssertNotNil(session.currentBookmark)
    session.flushPosition()
    XCTAssertEqual(
      StateStore(directory: directory).state(session.book.key).position?.locator, session.locator)
  }
  func testCoverRetainsPortraitAspectInLandscapeAndPortraitWindows() async throws {
    let oldLayout = Appearance.shared.layout
    Appearance.shared.layout = .single
    defer { Appearance.shared.layout = oldLayout }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/PortraitCover.epub")
    let session = ReaderSession(
      book: try EPUBParser.parse(Data(contentsOf: url)), store: StateStore(directory: directory))
    let web = ReaderWebView.makeWebView(
      session: session, coordinator: ReaderWebView.Coordinator(session))
    web.frame = NSRect(x: 0, y: 0, width: 900, height: 500)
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
    for size in [NSSize(width: 900, height: 500), NSSize(width: 740, height: 1000)] {
      web.frame.size = size
      session.configure()
      try await Task.sleep(for: .milliseconds(150))
      let values =
        try await web.callAsyncJavaScript(
          "const svg=document.querySelector('#reader-content svg');const box=svg.getBoundingClientRect();return {width:box.width,height:box.height,aspect:svg.getAttribute('preserveAspectRatio')}",
          arguments: [:], in: nil, contentWorld: .defaultClient) as? [String: Any]
      let width = try XCTUnwrap(values?["width"] as? Double)
      let height = try XCTUnwrap(values?["height"] as? Double)
      XCTAssertEqual(width / height, 470.0 / 700.0, accuracy: 0.001)
      XCTAssertLessThanOrEqual(height, Double(size.height) - 76)
      XCTAssertLessThanOrEqual(width, 640)
      XCTAssertEqual(values?["aspect"] as? String, "xMidYMid meet")
    }
    _ = try await web.callAsyncJavaScript(
      "document.querySelector('#reader-content svg').dispatchEvent(new MouseEvent('click',{bubbles:true}))",
      arguments: [:], in: nil, contentWorld: .defaultClient)
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertNotNil(session.image, "Clicking an SVG cover wrapper must open the cover image")
    session.image = nil
  }

  func testLegacyFootnotePopupAndHistoryReturn() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/LegacyNotes.epub")
    let session = ReaderSession(
      book: try EPUBParser.parse(Data(contentsOf: fixture)), store: StateStore(directory: directory)
    )
    let web = ReaderWebView.makeWebView(
      session: session, coordinator: ReaderWebView.Coordinator(session))
    web.frame = NSRect(x: 0, y: 0, width: 740, height: 900)
    let window = NSWindow(
      contentRect: web.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = web
    defer {
      session.close()
      web.configuration.userContentController.removeScriptMessageHandler(
        forName: "reader", contentWorld: .defaultClient)
      window.orderOut(nil)
    }
    for _ in 0..<200 {
      if session.ready && session.pageCount > 1 { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertTrue(session.ready)
    let original = session.locator
    let originalPage = session.page
    _ = try await web.callAsyncJavaScript(
      "document.getElementById('Ref-FTN-799').click()", arguments: [:], in: nil,
      contentWorld: .defaultClient)
    try await Task.sleep(for: .milliseconds(150))
    let note = try XCTUnwrap(session.footnotes.currentNote)
    XCTAssertGreaterThan(note.text.count, 20)
    XCTAssertEqual(session.locator, original)
    XCTAssertEqual(session.page, originalPage)
    session.footnotes.close()
    // The popover's Go to Note must create a real history entry.
    session.jumpToResource(note.path, fragment: note.fragment)
    for _ in 0..<200 {
      if session.ready && session.locator.progression > 0 { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertEqual(session.history.back.last, original)
    let noteLocation = session.locator
    session.goBack()
    for _ in 0..<200 {
      if session.ready && session.page == originalPage { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertEqual(session.locator.spineIndex, original.spineIndex)
    XCTAssertEqual(session.locator.progression, original.progression, accuracy: 0.000001)
    XCTAssertEqual(session.page, originalPage)
    session.goForward()
    for _ in 0..<200 {
      if session.ready && session.locator.progression == noteLocation.progression { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertEqual(session.locator.progression, noteLocation.progression, accuracy: 0.000001)
  }

  func testBookmarkAtEndOfChapterAndEOFSearchHighlight() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/MixedScripts.epub")
    let session = ReaderSession(
      book: try EPUBParser.parse(Data(contentsOf: url)), store: StateStore(directory: directory))
    let web = ReaderWebView.makeWebView(
      session: session, coordinator: ReaderWebView.Coordinator(session))
    web.frame = NSRect(x: 0, y: 0, width: 800, height: 700)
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
    let highlightedEnd =
      try await web.callAsyncJavaScript(
        """
        const content = document.getElementById('reader-content');
        const full = content.textContent.trimEnd();
        const suffix = full.slice(-4);
        reader.highlight(suffix);
        const h = CSS.highlights.get('reader-search');
        const ranges = h ? Array.from(h) : [];
        return ranges.some(r => r.toString() === suffix);
        """, arguments: [:], in: nil, contentWorld: .defaultClient) as? Bool
    XCTAssertEqual(highlightedEnd, true)

    session.jump(Locator(spineIndex: 0, progression: 1.0))
    try await Task.sleep(for: .milliseconds(150))
    session.toggleBookmark()
    XCTAssertNotNil(session.currentBookmark)
    session.locator.progression = session.visibleStart
    XCTAssertNotNil(
      session.currentBookmark, "Bookmark at progression 1.0 must stay matched on the last page")
  }

  func testEmptyNamedAndIDAnchorsSurviveRepaginationHistoryAndSave() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/MixedScripts.epub")
    let session = ReaderSession(
      book: try EPUBParser.parse(Data(contentsOf: url)),
      store: StateStore(directory: directory))
    let web = ReaderWebView.makeWebView(
      session: session, coordinator: ReaderWebView.Coordinator(session))
    web.frame = NSRect(x: 0, y: 0, width: 740, height: 900)
    defer {
      session.close()
      web.configuration.userContentController.removeScriptMessageHandler(
        forName: "reader", contentWorld: .defaultClient)
    }
    for _ in 0..<100 {
      if session.ready && session.pageCount > 1 { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertTrue(session.ready)
    _ = try await web.callAsyncJavaScript(
      """
      const target=document.createElementNS('http://www.w3.org/1999/xhtml','a');
      target.setAttribute('name','legacy-target'); target.id='empty-id';
      document.getElementById('end').before(target);
      """, arguments: [:], in: nil, contentWorld: .defaultClient)
    for fragment in ["legacy-target", "empty-id"] {
      session.jumpToResource(session.book.spine[0].path, fragment: fragment)
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertGreaterThan(session.page, 0)
      XCTAssertGreaterThan(session.locator.progression, 0.9)
      let passage = session.locator
      web.frame.size.width = 850
      session.configure()
      try await Task.sleep(for: .milliseconds(150))
      XCTAssertEqual(session.locator.progression, passage.progression, accuracy: 0.000001)
      session.jump(Locator(progression: 0.25))
      try await Task.sleep(for: .milliseconds(100))
      session.goBack()
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertEqual(session.locator.progression, passage.progression, accuracy: 0.000001)
      XCTAssertGreaterThan(session.page, 0)
      session.flushPosition()
      XCTAssertEqual(
        StateStore(directory: directory).state(session.book.key).position?.locator, passage)
    }
  }

  func testPublisherQuirksAndExactPassagePreservation() async throws {
    let html = """
      <?xml version="1.0" encoding="utf-8"?>
      <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
      <head>
        <title>Publisher Quirks</title>
        <style>
          .neg { margin-left: -24px; }
          .hang { text-indent: -18px; padding-left: 18px; }
          a.superscript { font-size: 75%; position: relative; top: -4px; }
        </style>
      </head>
      <body>
        <p class="neg">Negative margin paragraph.</p>
        <p><a id="empty-anchor"/>First anchored heading paragraph.</p>
        <p>Bracketed note without sup tag <a href="#fn1" id="rfn1">[1]</a> and CSS superscript <a class="superscript" href="#fn2" id="rfn2">2</a>, sibling cue <a id="cue3"/><a href="#fn3">*</a>, eNote <span class="eNote"><a href="#fn4" id="link4">[4]</a></span>, and self-linked <sup><a href="#fn5" id="link5">5</a></sup>.</p>
        <table style="width: 900px"><tr><td>ColA</td><td>ColB</td><td>LongWordWithoutSpacesToTestWrappingAcrossNarrowCells</td></tr></table>
        <pre>Preformatted text line that should wrap instead of overflowing into the next column across the viewport width.</pre>
        \(String(repeating: "<p class=\"hang\">1. Hanging indent bibliography item with enough words to span multiple pages across single and spread layouts.</p>\n", count: 35))
        <aside id="fn1"><p><a href="#rfn1">[1]</a> Note with <em>italics</em><br/>second line.</p></aside>
        <div class="_idFootnote" id="fn2"><p><a href="#rfn2">2</a> Second note text.</p></div>
        <p id="fn3"><a href="#cue3">*</a> Sibling-cue note text.</p>
        <p class="note"><a id="fn4"/>Fourth note via class.</p>
        <p><span id="fn5"/><sup><a href="#fn5">5</a></sup> Fifth note via matching marker.</p>
      </body>
      </html>
      """
    let opf = """
      <?xml version="1.0" encoding="utf-8"?>
      <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
          <dc:identifier id="uid">urn:uuid:11111111-2222-3333-4444-555555555555</dc:identifier>
          <dc:title>Publisher Quirks</dc:title>
        </metadata>
        <manifest>
          <item id="c1" href="chapter.xhtml" media-type="application/xhtml+xml"/>
        </manifest>
        <spine><itemref idref="c1"/></spine>
      </package>
      """
    let container = """
      <?xml version="1.0" encoding="utf-8"?>
      <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
        <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
      </container>
      """
    let epubData = Self.makeStoreEPUB([
      ("META-INF/container.xml", Data(container.utf8)),
      ("OEBPS/content.opf", Data(opf.utf8)),
      ("OEBPS/chapter.xhtml", Data(html.utf8)),
    ])

    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = StateStore(directory: directory)
    let book = try EPUBParser.parse(epubData)

    let oldLayout = Appearance.shared.layout
    let oldSize = Appearance.shared.size
    Appearance.shared.layout = .auto
    Appearance.shared.size = 19
    defer {
      Appearance.shared.layout = oldLayout
      Appearance.shared.size = oldSize
    }

    let session = ReaderSession(book: book, store: store)
    let web = ReaderWebView.makeWebView(
      session: session, coordinator: ReaderWebView.Coordinator(session))
    web.frame = NSRect(x: 0, y: 0, width: 760, height: 800)
    let window = NSWindow(
      contentRect: web.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = web
    for _ in 0..<100 {
      if session.ready && session.pageCount > 2 { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertTrue(session.ready)
    XCTAssertGreaterThan(session.pageCount, 2)

    // 1. Negative horizontal margin clamped and wide table/pre constrained inside column.
    let layoutCheck =
      try await web.callAsyncJavaScript(
        """
        const neg = getComputedStyle(document.querySelector('.neg')).marginLeft;
        const colW = document.getElementById('reader-content').clientWidth;
        const tableW = document.querySelector('table').getBoundingClientRect().width;
        const preW = document.querySelector('pre').getBoundingClientRect().width;
        return { neg, colW, tableW, preW };
        """, arguments: [:], in: nil, contentWorld: .defaultClient) as? [String: Any]
    XCTAssertEqual(layoutCheck?["neg"] as? String, "0px")
    XCTAssertLessThanOrEqual(
      try XCTUnwrap(layoutCheck?["tableW"] as? Double),
      try XCTUnwrap(layoutCheck?["colW"] as? Double) + 1)
    XCTAssertLessThanOrEqual(
      try XCTUnwrap(layoutCheck?["preW"] as? Double),
      try XCTUnwrap(layoutCheck?["colW"] as? Double) + 1)

    // 2. Bracketed [1] note (no <sup>) and CSS-superscript note both open with rich formatting.
    _ = try await web.callAsyncJavaScript(
      "document.getElementById('rfn1').click()", arguments: [:], in: nil,
      contentWorld: .defaultClient)
    try await Task.sleep(for: .milliseconds(100))
    let note1 = try XCTUnwrap(session.footnotes.currentNote)
    XCTAssertTrue(note1.text.contains("italics"))
    let rendered1 = try XCTUnwrap(note1.attributedText)
    XCTAssertTrue(String(rendered1.characters).contains("\nsecond line"))
    session.footnotes.close()

    _ = try await web.callAsyncJavaScript(
      "document.getElementById('rfn2').click()", arguments: [:], in: nil,
      contentWorld: .defaultClient)
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertTrue(session.footnotes.currentNote?.text.contains("Second note text") == true)
    session.footnotes.close()

    for (selector, expected) in [
      ("a[href='#fn3']", "Sibling-cue note text"),
      ("#link4", "Fourth note via class"),
      ("#link5", "Fifth note via matching marker"),
    ] {
      _ = try await web.callAsyncJavaScript(
        "document.querySelector(sel).click()", arguments: ["sel": selector], in: nil,
        contentWorld: .defaultClient)
      try await Task.sleep(for: .milliseconds(100))
      XCTAssertTrue(
        session.footnotes.currentNote?.text.contains(expected) == true,
        "Expected footnote popover for \(selector)")
      session.footnotes.close()
    }

    // 3. Turn forward, verify passage preservation through resize (1<->2 cols), font change, and reopen.
    session.turn(1)
    try await Task.sleep(for: .milliseconds(150))
    let expectedProgression = session.locator.progression
    let expectedSnippet = session.snippet
    XCTAssertGreaterThan(expectedProgression, 0)

    web.frame.size.width = 1150
    for _ in 0..<40 {
      if session.columns == 2 { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertEqual(session.columns, 2)
    XCTAssertEqual(session.locator.progression, expectedProgression, accuracy: 0.000001)

    Appearance.shared.size = 24
    session.configure()
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertEqual(session.locator.progression, expectedProgression, accuracy: 0.000001)

    session.flushPosition()
    session.close()
    web.configuration.userContentController.removeScriptMessageHandler(
      forName: "reader", contentWorld: .defaultClient)
    window.orderOut(nil)

    // Reopen in a fresh session and confirm exact passage restoration.
    Appearance.shared.size = 19
    let reopened = ReaderSession(book: book, store: StateStore(directory: directory))
    let web2 = ReaderWebView.makeWebView(
      session: reopened, coordinator: ReaderWebView.Coordinator(reopened))
    web2.frame = NSRect(x: 0, y: 0, width: 760, height: 800)
    let window2 = NSWindow(
      contentRect: web2.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window2.contentView = web2
    defer {
      reopened.close()
      web2.configuration.userContentController.removeScriptMessageHandler(
        forName: "reader", contentWorld: .defaultClient)
      window2.orderOut(nil)
    }
    for _ in 0..<100 {
      if reopened.ready && !reopened.snippet.isEmpty { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertTrue(reopened.ready)
    XCTAssertEqual(reopened.locator.progression, expectedProgression, accuracy: 0.000001)
    XCTAssertEqual(reopened.snippet.prefix(24), expectedSnippet.prefix(24))
  }

  private static func makeStoreEPUB(_ entries: [(String, Data)]) -> Data {
    var body = Data()
    var central = Data()
    func appendU16(_ d: inout Data, _ v: UInt16) {
      var le = v.littleEndian
      d.append(Data(bytes: &le, count: 2))
    }
    func appendU32(_ d: inout Data, _ v: UInt32) {
      var le = v.littleEndian
      d.append(Data(bytes: &le, count: 4))
    }
    for (name, data) in entries {
      let nameData = Data(name.utf8)
      let crc = data.withUnsafeBytes { buf -> UInt32 in
        guard let base = buf.bindMemory(to: Bytef.self).baseAddress else { return 0 }
        return UInt32(zlib.crc32(0, base, uInt(buf.count)))
      }
      let offset = UInt32(body.count)
      appendU32(&body, 0x0403_4b50)
      appendU16(&body, 20)
      appendU16(&body, 0)
      appendU16(&body, 0)
      appendU16(&body, 0)
      appendU16(&body, 0)
      appendU32(&body, crc)
      appendU32(&body, UInt32(data.count))
      appendU32(&body, UInt32(data.count))
      appendU16(&body, UInt16(nameData.count))
      appendU16(&body, 0)
      body.append(nameData)
      body.append(data)

      appendU32(&central, 0x0201_4b50)
      appendU16(&central, 20)
      appendU16(&central, 20)
      appendU16(&central, 0)
      appendU16(&central, 0)
      appendU16(&central, 0)
      appendU16(&central, 0)
      appendU32(&central, crc)
      appendU32(&central, UInt32(data.count))
      appendU32(&central, UInt32(data.count))
      appendU16(&central, UInt16(nameData.count))
      appendU16(&central, 0)
      appendU16(&central, 0)
      appendU16(&central, 0)
      appendU16(&central, 0)
      appendU32(&central, 0)
      appendU32(&central, offset)
      central.append(nameData)
    }
    let cdOffset = UInt32(body.count)
    body.append(central)
    appendU32(&body, 0x0605_4b50)
    appendU16(&body, 0)
    appendU16(&body, 0)
    appendU16(&body, UInt16(entries.count))
    appendU16(&body, UInt16(entries.count))
    appendU32(&body, UInt32(central.count))
    appendU32(&body, cdOffset)
    appendU16(&body, 0)
    return body
  }

  func testImageFitWaitsForARealViewport() {
    let scroll = ImageScrollView(frame: .zero)
    let image = NSImageView(frame: NSRect(x: 0, y: 0, width: 400, height: 180))
    scroll.documentView = image
    scroll.maxMagnification = 8
    scroll.fit()
    XCTAssertEqual(scroll.magnification, 1)
    scroll.frame = NSRect(x: 0, y: 0, width: 10, height: 10)
    scroll.layoutSubtreeIfNeeded()
    scroll.fit()
    XCTAssertLessThan(scroll.fitMagnification, 0.1)
    scroll.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
    scroll.layoutSubtreeIfNeeded()
    XCTAssertGreaterThan(scroll.fitMagnification, 1)
    XCTAssertEqual(scroll.magnification, scroll.fitMagnification, accuracy: 0.001)
  }
}
