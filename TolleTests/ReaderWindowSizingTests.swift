import AppKit
import SwiftUI
import XCTest

@testable import Tolle

@MainActor final class ReaderWindowSizingTests: XCTestCase {
  func testDefaultFrameIsPortraitAndFitsDifferentScreens() {
    for screen in [
      NSRect(x: 0, y: 0, width: 1440, height: 860), NSRect(x: 0, y: 88, width: 3440, height: 1322),
      NSRect(x: 1440, y: 0, width: 1280, height: 680),
    ] {
      let frame = ReaderWindowSizing.portraitFrame(
        in: screen, around: NSRect(x: screen.minX + 30, y: 30, width: 1100, height: 540))
      XCTAssertLessThan(frame.width, frame.height)
      XCTAssertTrue(screen.contains(frame))
      XCTAssertLessThanOrEqual(frame.width, 740)
    }
  }
  func testLegacyLandscapeMigratesOnceAndSubsequentChoiceRestores() throws {
    let suite = "tolle-window-test-" + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let key = UUID().uuidString
    defer {
      defaults.removePersistentDomain(forName: suite)
      NSWindow.removeFrame(usingName: key)
    }
    let window = NSWindow(
      contentRect: NSRect(x: 100, y: 100, width: 1000, height: 540),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.saveFrame(usingName: key)
    ReaderWindowSizing.configure(window, bookKey: key, defaults: defaults)
    XCTAssertLessThan(window.frame.width, window.frame.height)
    let deliberate = NSRect(x: 100, y: 120, width: 1050, height: 680)
    window.setFrame(deliberate, display: false)
    window.saveFrame(usingName: key)
    window.setFrameAutosaveName("")
    let reopened = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 700, height: 1000), styleMask: [.titled, .resizable],
      backing: .buffered, defer: false)
    ReaderWindowSizing.configure(reopened, bookKey: key, defaults: defaults)
    XCTAssertEqual(reopened.frame.size, deliberate.size)
    reopened.setFrameAutosaveName("")
    reopened.orderOut(nil)
    window.orderOut(nil)
  }

  func testNativeToolbarItemsHideWithoutChangingReadingArea() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/MixedScripts.epub")
    let session = ReaderSession(
      book: try EPUBParser.parse(Data(contentsOf: fixture)), store: StateStore(directory: directory)
    )
    session.chromePinned = true
    let host = NSHostingController(rootView: ReadingView(session: session))
    let window = NSWindow(contentViewController: host)
    window.setContentSize(NSSize(width: 740, height: 900))
    window.makeKeyAndOrderFront(nil)
    defer {
      session.close()
      window.orderOut(nil)
    }
    for _ in 0..<100 {
      if session.ready && window.toolbar != nil { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    let toolbar = try XCTUnwrap(window.toolbar)
    let before = toolbar.items.filter { !$0.isHidden }.count
    XCTAssertGreaterThan(before, 1)
    let frame = try XCTUnwrap(session.webView).frame
    let location = session.locator
    session.chromeVisible = false
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertLessThan(toolbar.items.filter { !$0.isHidden }.count, before)
    XCTAssertTrue(toolbar.isVisible, "Keep toolbar height stable while hiding its native items")
    XCTAssertEqual(session.webView?.frame, frame)
    XCTAssertEqual(session.locator, location)
    session.revealChrome()
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(toolbar.items.filter { !$0.isHidden }.count, before)
    XCTAssertEqual(session.webView?.frame, frame)
  }
}
