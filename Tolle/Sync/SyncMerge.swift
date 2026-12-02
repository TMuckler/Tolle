import Foundation

enum SyncMerge {
  static func merge(_ a: BookState, _ b: BookState, now: Date = Date()) -> BookState {
    let position: SavedPosition?
    switch (a.position, b.position) {
    case (nil, let p), (let p, nil): position = p
    case (let x?, let y?):
      if x.timestamp != y.timestamp {
        position = x.timestamp > y.timestamp ? x : y
      } else {
        position = positionOrder(x) >= positionOrder(y) ? x : y
      }
    }
    var dead: [UUID: BookmarkTombstone] = [:]
    for tombstone in a.tombstones + b.tombstones {
      if dead[tombstone.id].map({ $0.deleted >= tombstone.deleted }) != true {
        dead[tombstone.id] = tombstone
      }
    }
    var bookmarks: [UUID: Bookmark] = [:]
    for bookmark in a.bookmarks + b.bookmarks where dead[bookmark.id] == nil {
      if let existing = bookmarks[bookmark.id] {
        if bookmark.created < existing.created
          || (bookmark.created == existing.created && bookmark.snippet < existing.snippet)
        {
          bookmarks[bookmark.id] = bookmark
        }
      } else {
        bookmarks[bookmark.id] = bookmark
      }
    }
    let cutoff = now.addingTimeInterval(-90 * 24 * 60 * 60)
    return BookState(
      position: position,
      bookmarks: bookmarks.values.sorted { $0.id.uuidString < $1.id.uuidString },
      tombstones: dead.values.filter { $0.deleted >= cutoff }.sorted {
        $0.id.uuidString < $1.id.uuidString
      })
  }
  private static func positionOrder(_ p: SavedPosition) -> String {
    "\(p.device)|\(p.locator.spineIndex)|\(p.locator.progression)"
  }
}
