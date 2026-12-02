import WebKit
import XCTest

@testable import Tolle

@MainActor final class PageMeasurerTests: XCTestCase {
  func testTimedOutLoadDoesNotSkipFollowingChapter() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/MixedScripts.epub")
    let session = ReaderSession(
      book: try EPUBParser.parse(Data(contentsOf: url)),
      store: StateStore(directory: directory))
    let handler = StalledChapterHandler(book: session.book)
    let measurer = PageMeasurer(
      session: session, size: NSSize(width: 740, height: 900),
      timeout: .seconds(1), schemeHandler: handler)
    defer {
      measurer.stop()
      session.close()
    }
    for _ in 0..<120 {
      if session.chapterOffsets[1] != nil { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertTrue(handler.cancelledStalledLoad)
    XCTAssertNil(session.chapterOffsets[0], "The deliberately stalled chapter timed out")
    XCTAssertNotNil(
      session.chapterOffsets[1], "Cancellation of the old load must not skip this chapter")
    XCTAssertGreaterThan(session.chapterOffsets[1]?.count ?? 0, 0)
  }
}

@MainActor private final class StalledChapterHandler: NSObject, WKURLSchemeHandler {
  let underlying: BookSchemeHandler
  let stalledPath: String
  var cancelledStalledLoad = false
  init(book: Book) {
    underlying = BookSchemeHandler(book: book)
    stalledPath = "/" + book.spine[0].path
  }
  func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
    if task.request.url?.path != stalledPath { underlying.webView(webView, start: task) }
  }
  func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
    if task.request.url?.path == stalledPath { cancelledStalledLoad = true }
    underlying.webView(webView, stop: task)
  }
}
