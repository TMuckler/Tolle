import SwiftUI

struct BookWindow: View {
  let document: EPUBDocument
  let fileURL: URL?
  @State private var session: ReaderSession?
  @State private var error: String?
  var body: some View {
    Group {
      if let session {
        ReadingView(session: session)
      } else if let error {
        ContentUnavailableView(
          "Unable to Open Book", systemImage: "book.closed", description: Text(error))
      } else {
        ProgressView("Opening book…")
      }
    }
    .frame(minWidth: 500, minHeight: 480)
    .navigationTitle(session?.book.title ?? AppIdentity.name)
    .task {
      do {
        let data = document.data
        let book = try await Task.detached(priority: .userInitiated) { try EPUBParser.parse(data) }
          .value
        if let fileURL { StateStore.shared.rememberFile(fileURL, key: book.key) }
        session = ReaderSession(book: book)
        session?.fileAccess = FileAccess(key: book.key)
      } catch { self.error = error.localizedDescription }
    }
  }
}
