import Foundation

/// Retains the app-scoped access grant for the document window's lifetime.
final class FileAccess: @unchecked Sendable {
  let url: URL
  private let started: Bool
  init?(key: String) {
    guard let data = UserDefaults.standard.data(forKey: "fileBookmark." + key) else { return nil }
    var stale = false
    guard
      let url = try? URL(
        resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil,
        bookmarkDataIsStale: &stale)
    else { return nil }
    self.url = url
    started = url.startAccessingSecurityScopedResource()
    if stale,
      let refreshed = try? url.bookmarkData(
        options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    {
      UserDefaults.standard.set(refreshed, forKey: "fileBookmark." + key)
    }
  }
  deinit { if started { url.stopAccessingSecurityScopedResource() } }
}
