import XCTest

@testable import Tolle

@MainActor final class TerminationTests: XCTestCase {
  func testQuitSavesLocallyAndWaitsForCoordinatedSync() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let folder = root.appendingPathComponent("sync")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = StateStore(directory: root.appendingPathComponent("local"))
    let sync = SyncFolder(store: store, folder: folder)
    defer { sync.stop() }
    let bookmark = Bookmark(
      locator: Locator(progression: 0.8), chapterTitle: "Chapter", snippet: "Passage")
    let removed = UUID()
    let state = BookState(
      position: SavedPosition(locator: bookmark.locator, timestamp: Date(), device: "Test Mac"),
      bookmarks: [bookmark], tombstones: [BookmarkTombstone(id: removed, deleted: Date())])
    let quit = QuitCoordinator()
    let completed = expectation(description: "Quit replied after the coordinated write")
    quit.start(
      save: {
        store.save(state, key: "book")
        sync.enqueue("book")  // A pending debounce must be replaced by the final immediate save.
      },
      synchronize: {
        await sync.flushForTermination()
      },
      completion: {
        do {
          let local = try JSONDecoder().decode(
            BookState.self, from: Data(contentsOf: store.file("book")))
          let remote = try JSONDecoder().decode(
            BookState.self, from: Data(contentsOf: folder.appendingPathComponent("book.json")))
          XCTAssertEqual(local, state)
          XCTAssertEqual(remote.position, state.position)
          XCTAssertEqual(remote.bookmarks, state.bookmarks)
          XCTAssertEqual(remote.tombstones, state.tombstones)
        } catch { XCTFail("Quit replied before data was written: \(error)") }
        completed.fulfill()
      })
    await fulfillment(of: [completed], timeout: 5)
  }

  func testUnavailableSyncCannotBlockQuitOrReplyTwice() async throws {
    let quit = QuitCoordinator()
    var saved = false
    var replies = 0
    var cancelled = false
    let completed = expectation(description: "Quit deadline")
    quit.start(
      timeout: .milliseconds(100), save: { saved = true },
      synchronize: {
        XCTAssertTrue(saved, "Local saving must happen before waiting for sync")
        do { try await Task.sleep(for: .seconds(60)) } catch { cancelled = true }
      },
      completion: {
        replies += 1
        completed.fulfill()
      })
    XCTAssertTrue(saved, "The save must be synchronous")
    await fulfillment(of: [completed], timeout: 2)
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertTrue(cancelled)
    XCTAssertEqual(replies, 1)
  }
}
