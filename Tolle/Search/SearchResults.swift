import SwiftUI

struct SearchResults: View {
  @Bindable var session: ReaderSession
  var body: some View {
    VStack(spacing: 8) {
      NativeSearchField(
        text: $session.searchQuery, editingChanged: { session.editingSearch = $0 },
        submit: { session.nextMatch(1) }, cancel: { session.clearSearch() }
      ).frame(height: 24).padding(.horizontal, 12)
        .onChange(of: session.searchQuery) { session.search() }
      if session.searching { ProgressView().controlSize(.small) }
      List {
        ForEach(Array(Set(session.searchHits.map(\.spineIndex))).sorted(), id: \.self) { chapter in
          Section(session.book.chapterTitle(chapter)) {
            ForEach(session.searchHits.filter { $0.spineIndex == chapter }) { hit in
              Button {
                session.jumpToHit(hit)
              } label: {
                HStack(alignment: .top, spacing: 8) {
                  Text(hit.context).lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
                  Text(
                    "\(session.pageNumber(Locator(spineIndex:hit.spineIndex,progression:hit.progression)))"
                  ).foregroundStyle(.secondary).monospacedDigit()
                }
              }.buttonStyle(.plain).padding(.vertical, 3)
            }
          }
        }
      }.listStyle(.sidebar).scrollContentBackground(.hidden)
      if !session.searchQuery.isEmpty {
        Text("\(session.searchHits.count) matches").font(.caption).foregroundStyle(.secondary)
          .padding(.bottom, 8)
      }
    }
    .onDisappear { session.editingSearch = false }
  }
}
