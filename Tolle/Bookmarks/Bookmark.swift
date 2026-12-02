import Foundation

struct Bookmark: Codable, Identifiable, Equatable, Sendable {
  var id: UUID = UUID()
  var locator: Locator
  var chapterTitle: String
  var snippet: String
  var created: Date = Date()
}
struct BookmarkTombstone: Codable, Equatable, Sendable {
  var id: UUID
  var deleted: Date
}
