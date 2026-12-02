import Foundation

struct SavedPosition: Codable, Equatable, Sendable {
  var locator: Locator
  var timestamp: Date
  var device: String
}
struct BookState: Codable, Equatable, Sendable {
  var position: SavedPosition?
  var bookmarks: [Bookmark] = []
  var tombstones: [BookmarkTombstone] = []
  init(
    position: SavedPosition? = nil, bookmarks: [Bookmark] = [], tombstones: [BookmarkTombstone] = []
  ) {
    self.position = position
    self.bookmarks = bookmarks
    self.tombstones = tombstones
  }
  enum CodingKeys: CodingKey { case position, bookmarks, tombstones }
  init(from decoder: any Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    position = try c.decodeIfPresent(SavedPosition.self, forKey: .position)
    bookmarks = try c.decodeIfPresent([Bookmark].self, forKey: .bookmarks) ?? []
    tombstones = try c.decodeIfPresent([BookmarkTombstone].self, forKey: .tombstones) ?? []
  }
}
@MainActor @Observable final class StateStore {
  static let shared = StateStore()
  private(set) var states: [String: BookState] = [:]
  var lastError: String?
  private let publishesSync: Bool
  let directory: URL
  init(directory: URL? = nil) {
    publishesSync = directory == nil
    self.directory =
      directory
      ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(AppIdentity.dataDirectory)
    do {
      try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    } catch { lastError = error.localizedDescription }
  }
  func state(_ key: String) -> BookState {
    if let state = states[key] { return state }
    let state =
      (try? JSONDecoder().decode(BookState.self, from: Data(contentsOf: file(key)))) ?? BookState()
    states[key] = state
    return state
  }
  func file(_ key: String) -> URL { directory.appendingPathComponent(key + ".json") }
  func save(_ state: BookState, key: String, publish: Bool = true) {
    states[key] = state
    do {
      let data = try JSONEncoder().encode(state)
      try data.write(to: file(key), options: .atomic)
      lastError = nil
    } catch { lastError = "Reading data couldn't be saved: \(error.localizedDescription)" }
    if publish && publishesSync { SyncFolder.shared.enqueue(key) }
  }
  func updatePosition(_ locator: Locator, key: String, date: Date) {
    var state = state(key)
    guard state.position.map({ $0.timestamp <= date }) ?? true else { return }
    state.position = SavedPosition(
      locator: locator, timestamp: date, device: Host.current().localizedName ?? "Mac")
    save(state, key: key)
  }
  func rememberFile(_ url: URL, key: String) {
    let started = url.startAccessingSecurityScopedResource()
    defer { if started { url.stopAccessingSecurityScopedResource() } }
    if let data = try? url.bookmarkData(
      options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
    {
      UserDefaults.standard.set(data, forKey: "fileBookmark." + key)
    }
  }
}
