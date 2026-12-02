import SwiftUI

struct ReaderSidebar: View {
  @Bindable var session: ReaderSession
  @State private var selected: UUID?
  var body: some View {
    VStack(spacing: 0) {
      if session.sidebarTab == .search {
        HStack {
          Text("Search").foregroundStyle(.secondary)
          Spacer()
          Button("Done") {
            session.sidebarTab = .contents
            session.clearSearch()
          }.buttonStyle(.link)
        }.padding(12)
        SearchResults(session: session)
      } else {
        Picker("Sidebar", selection: $session.sidebarTab) {
          Text("Contents").tag(SidebarTab.contents)
          Text("Bookmarks").tag(SidebarTab.bookmarks)
        }.pickerStyle(.segmented).padding(12)
        if session.sidebarTab == .contents {
          List { ForEach(session.book.toc) { entry in TOCRow(entry: entry, session: session) } }
            .listStyle(.sidebar).scrollContentBackground(.hidden)
        } else if session.sidebarTab == .bookmarks {
          List(selection: $selected) {
            ForEach(session.bookmarks) { bookmark in
              Button {
                session.jump(bookmark.locator)
              } label: {
                VStack(alignment: .leading, spacing: 5) {
                  HStack {
                    Text(bookmark.chapterTitle).font(.headline)
                    Spacer()
                    Text("\(session.pageNumber(bookmark.locator))").monospacedDigit()
                      .foregroundStyle(.secondary)
                  }
                  Text(bookmark.snippet).lineLimit(3).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
              }.buttonStyle(.plain).tag(bookmark.id)
                .contextMenu {
                  Button("Remove Bookmark", role: .destructive) {
                    session.removeBookmark(bookmark.id)
                  }
                }
                .swipeActions {
                  Button("Remove", role: .destructive) { session.removeBookmark(bookmark.id) }
                }
            }
            .onDelete { offsets in
              let ids = offsets.map { session.bookmarks[$0].id }
              ids.forEach(session.removeBookmark)
            }
          }.listStyle(.sidebar).scrollContentBackground(.hidden)
            .onDeleteCommand { if let selected { session.removeBookmark(selected) } }
            .overlay {
              if session.bookmarks.isEmpty {
                ContentUnavailableView(
                  "No Bookmarks", systemImage: "bookmark",
                  description: Text("Bookmark a page to return to it later."))
              }
            }
        }
      }
    }
    .background(Color(hex: Appearance.shared.palette(dark: session.dark).sidebar))
    .navigationSplitViewColumnWidth(min: 240, ideal: 290, max: 400)
  }
}
private struct TOCRow: View {
  let entry: TOCEntry
  let session: ReaderSession
  var body: some View {
    if entry.children.isEmpty {
      link
    } else {
      DisclosureGroup {
        ForEach(entry.children) { TOCRow(entry: $0, session: session) }
      } label: {
        link
      }
    }
  }
  var link: some View {
    Button {
      session.jump(entry)
    } label: {
      Text(entry.title).frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Color(hex: Appearance.shared.palette(dark: session.dark).text))
        .fontWeight(
          entry.path == (session.locator.resourcePath ?? session.book.spine[session.locator.spineIndex].path)
            ? .semibold : .regular)
    }.buttonStyle(.plain).accessibilityLabel(entry.title)
  }
}
