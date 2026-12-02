import SwiftUI

struct ReadingView: View {
  @Bindable var session: ReaderSession
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var appearanceVisible = false
  private var palette: Palette { Appearance.shared.palette(dark: colorScheme == .dark) }
  var body: some View {
    NavigationSplitView(
      columnVisibility: Binding(
        get: { session.sidebarVisible ? .all : .detailOnly },
        set: { session.sidebarVisible = $0 != .detailOnly })
    ) {
      ReaderSidebar(session: session)
    } detail: {
      VStack(spacing: 0) {
        ZStack {
          ReaderWebView(session: session)
          if let remote = session.remotePosition {
            VStack {
              Spacer()
              Button(
                "Continue from page \(session.pageNumber(remote.locator)) (from \(remote.device))?"
              ) { session.continueRemote() }.buttonStyle(.bordered).controlSize(.small).padding(
                .bottom, 44)
            }
          }
          if session.backPillVisible, let target = session.history.back.last {
            VStack {
              Spacer()
              Button {
                session.goBack()
              } label: {
                Label("Back to page \(session.pageNumber(target))", systemImage: "chevron.backward")
              }.buttonStyle(.bordered).controlSize(.small).padding(.bottom, 12)
            }.opacity(session.chromeVisible ? 1 : 0)
          }
          if session.currentBookmark != nil {
            VStack {
              HStack {
                Spacer()
                Image(systemName: "bookmark.fill").font(.system(size: 28)).foregroundStyle(
                  Color(hex: "#E0453A")
                ).padding(.trailing, 24)
              }
              Spacer()
            }.allowsHitTesting(false).accessibilityLabel("Bookmarked page")
          }
          if let error = session.error {
            ContentUnavailableView {
              Label("Chapter Unavailable", systemImage: "book.closed")
            } description: {
              Text(error)
            } actions: {
              Button("Next Chapter") { session.turnChapter(1) }
            }
          }
        }
        HStack {
          Text(
            session.locator.resourcePath == nil
              ? "\(max(0,session.chapterCounts[session.locator.spineIndex]-(session.page+1)*session.columns)) pages left in chapter"
              : "Page \(session.page + 1) of \(session.pageCount)"
          ).frame(maxWidth: .infinity, alignment: .leading)
          ProgressView(value: session.progress).frame(width: 140).accessibilityLabel(
            "Book progress")
          Text("\(session.currentPage) of \(session.totalPages)").monospacedDigit().frame(
            maxWidth: .infinity, alignment: .trailing)
        }
        .font(.system(size: 11)).foregroundStyle(Color(hex: palette.secondary)).padding(
          .horizontal, 28
        ).frame(height: 28)
        .opacity(session.chromeVisible ? 1 : 0)
      }
    }
    .foregroundStyle(Color(hex: palette.text), Color(hex: palette.secondary))
    .navigationTitle(session.book.title)
    .preferredColorScheme(
      Appearance.shared.theme == .system
        ? nil : Appearance.shared.palette(dark: colorScheme == .dark).dark ? .dark : .light
    )
    .focusedSceneValue(\.reader, session)
    .overlay(alignment: .bottom) {
      if let error = session.store.lastError {
        Text(error).font(.caption).foregroundStyle(Color(hex: palette.text)).padding(12).background(
          Color(hex: palette.background)
        ).padding(.bottom, 30).accessibilityLabel(error)
      }
    }
    .overlay { if let image = session.image { ImageViewer(image: image, session: session) } }
    .background(
      WindowBridge(
        session: session, showChrome: session.chromeVisible, background: palette.background
      ).frame(width: 0, height: 0)
    )
    .background(Color(hex: Appearance.shared.palette(dark: colorScheme == .dark).background))
    .toolbar {
      ToolbarItem {
        Button {
          session.startSearch()
        } label: {
          Label("Search in Book", systemImage: "magnifyingglass")
        }.help("Search in book")
      }.hidden(!session.chromeVisible)
      ToolbarItem {
        Button {
          session.toggleBookmark()
        } label: {
          Label(
            "Toggle Bookmark",
            systemImage: session.currentBookmark == nil ? "bookmark" : "bookmark.fill")
        }.foregroundStyle(
          session.currentBookmark == nil ? Color(hex: palette.secondary) : Color(hex: "#E0453A")
        ).help("Bookmark this page")
      }.hidden(!session.chromeVisible)
      ToolbarItem {
        Button {
          appearanceVisible.toggle()
          session.revealChrome()
        } label: {
          Label("Appearance", systemImage: "textformat.size")
        }.help("Appearance").popover(isPresented: $appearanceVisible) {
          AppearancePopover(dark: session.dark)
        }
      }.hidden(!session.chromeVisible)
      ToolbarItem {
        Button {
          session.goBack()
        } label: {
          Label("Back", systemImage: "chevron.backward")
        }.help("Back (⌘[)").disabled(session.history.back.isEmpty)
      }.hidden(!session.chromeVisible)
      ToolbarItem {
        Button {
          session.goForward()
        } label: {
          Label("Forward", systemImage: "chevron.forward")
        }.help("Forward (⌘])").disabled(session.history.forward.isEmpty)
      }.hidden(!session.chromeVisible)
    }
    .onChange(of: session.store.states[session.book.key]?.position) {
      session.checkRemotePosition()
    }
    .onChange(of: appearanceVisible) { _, value in
      session.chromePinned = value
      session.revealChrome()
    }
    .onChange(of: session.editingSearch) { session.revealChrome() }
    .onChange(of: session.sidebarVisible) { _, visible in
      if !visible { session.editingSearch = false }
    }
    .onChange(of: session.sidebarTab) { _, tab in
      if tab != .search { session.editingSearch = false }
    }
    .onReceive(NotificationCenter.default.publisher(for: .translationsChanged)) { _ in
      session.scripture.close()
      if let web = session.webView { ScriptureScripts.refresh(web) }
      session.configure()
    }
    .onChange(of: ScripturePreferences.shared.linkReferences) {
      session.scripture.close()
      session.configure()
    }
    .onChange(of: Appearance.shared.theme) { session.configure() }
    .onChange(of: Appearance.shared.font) { session.configure() }
    .onChange(of: Appearance.shared.size) { session.configure() }
    .onChange(of: Appearance.shared.layout) { session.configure() }
    .onAppear {
      session.dark = colorScheme == .dark
      session.reduceMotion = reduceMotion
      session.checkRemotePosition()
      session.revealChrome()
    }
    .onChange(of: colorScheme) { _, value in
      session.dark = value == .dark
      session.configure()
    }
    .onChange(of: reduceMotion) { _, value in
      session.reduceMotion = value
      session.configure()
    }
  }
}
