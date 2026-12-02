import XCTest

@testable import Tolle

final class SyncTests: XCTestCase {
  let now = Date(timeIntervalSince1970: 1_800_000_000)
  func position(_ seconds: Double, _ device: String) -> SavedPosition {
    SavedPosition(
      locator: Locator(spineIndex: 2, progression: seconds / 100),
      timestamp: now.addingTimeInterval(seconds), device: device)
  }
  func testNewestAndSymmetry() {
    let a = BookState(position: position(10, "A"))
    let b = BookState(position: position(20, "B"))
    XCTAssertEqual(SyncMerge.merge(a, b, now: now).position, b.position)
    XCTAssertEqual(SyncMerge.merge(a, b, now: now), SyncMerge.merge(b, a, now: now))
  }
  func testUnionDeletionAndStaleDevice() {
    let x = Bookmark(locator: Locator(), chapterTitle: "A", snippet: "one")
    let y = Bookmark(locator: Locator(progression: 0.5), chapterTitle: "B", snippet: "two")
    let a = BookState(bookmarks: [x])
    let b = BookState(bookmarks: [y], tombstones: [BookmarkTombstone(id: x.id, deleted: now)])
    let merged = SyncMerge.merge(a, b, now: now)
    XCTAssertEqual(merged.bookmarks.map(\.id), [y.id])
    XCTAssertEqual(SyncMerge.merge(merged, a, now: now), merged)
  }
  func testConcurrentEditsAssociativityAndExpiry() {
    let x = Bookmark(locator: Locator(), chapterTitle: "A", snippet: "one")
    let y = Bookmark(locator: Locator(), chapterTitle: "B", snippet: "two")
    let a = BookState(position: position(10, "A"), bookmarks: [x])
    let b = BookState(position: position(20, "B"), bookmarks: [y])
    let c = BookState(tombstones: [BookmarkTombstone(id: x.id, deleted: now)])
    XCTAssertEqual(
      SyncMerge.merge(SyncMerge.merge(a, b, now: now), c, now: now),
      SyncMerge.merge(a, SyncMerge.merge(b, c, now: now), now: now))
    XCTAssertTrue(
      SyncMerge.merge(
        BookState(tombstones: [
          BookmarkTombstone(id: x.id, deleted: now.addingTimeInterval(-91 * 86400))
        ]), BookState(), now: now
      ).tombstones.isEmpty)
  }
  func testCoordinatedReadMergeWrite() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let disk = SyncDisk()
    let a = BookState(position: position(10, "A"))
    let b = BookState(position: position(20, "B"))
    _ = try await disk.exchange(folder: dir, key: "book", local: a)
    let merged = try await disk.exchange(folder: dir, key: "book", local: b)
    XCTAssertEqual(merged.position, b.position)
  }
  @MainActor func testFirstOpenPreservesRemotePositionAndOpenWindowDoesNotJump() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("TestBooks/MixedScripts.epub")
    let store = StateStore(directory: directory)
    let session = ReaderSession(book: try EPUBParser.parse(Data(contentsOf: url)), store: store)
    defer { session.close() }
    let remote = SavedPosition(
      locator: Locator(progression: 0.7), timestamp: Date().addingTimeInterval(-60),
      device: "Other Mac")
    store.save(BookState(position: remote), key: session.book.key)
    store.updatePosition(Locator(), key: session.book.key, date: session.positionDate)
    XCTAssertEqual(
      store.state(session.book.key).position, remote,
      "Opening at the start must not supersede the other Mac's reading event")
    session.checkRemotePosition()
    XCTAssertEqual(session.locator, remote.locator)
    session.userMoved = true
    let later = SavedPosition(
      locator: Locator(progression: 0.9), timestamp: Date(), device: "Other Mac")
    store.save(BookState(position: later), key: session.book.key)
    session.checkRemotePosition()
    XCTAssertEqual(session.locator, remote.locator)
    XCTAssertEqual(session.remotePosition, later)
    session.continueRemote()
    XCTAssertEqual(session.locator, later.locator)
    XCTAssertNil(session.remotePosition)
    XCTAssertGreaterThan(session.positionDate, later.timestamp)
  }

}
