import SwiftUI
import WebKit

@MainActor @Observable final class ReaderSession {
  let book: Book
  let store: StateStore
  var locator = Locator()
  var page = 0
  var pageCount = 1
  var columns = 1
  var snippet = ""
  var visibleStart = 0.0
  var visibleEnd = 1.0
  var chapterCounts: [Int]
  var chapterOffsets: [[Double]?]
  @ObservationIgnored var measurer: PageMeasurer?
  @ObservationIgnored var measureTask: Task<Void, Never>?
  @ObservationIgnored var fileAccess: FileAccess?
  @ObservationIgnored let openedAt = Date()
  @ObservationIgnored var userMoved = false
  var remotePosition: SavedPosition?
  var image: ReaderImage?
  var imageZoomDelta = 0
  var searchQuery = ""
  var searchHits: [SearchHit] = []
  var searching = false
  var editingSearch = false
  var selectedHit: String?
  @ObservationIgnored let searchIndex = BookSearch()
  @ObservationIgnored var searchTask: Task<Void, Never>?
  var ready = false
  var error: String?
  var chromeVisible = true
  var chromePinned = false
  var sidebarVisible = false
  var sidebarTab = SidebarTab.contents
  var history = NavigationHistory()
  var backPillVisible = false
  var dark = false
  var reduceMotion = false
  @ObservationIgnored let scripture = ScripturePresenter()
  @ObservationIgnored let footnotes = FootnotePresenter()
  @ObservationIgnored weak var webView: BookWebView?
  @ObservationIgnored var pending: [String: Any] = [:]
  @ObservationIgnored var saveTask: Task<Void, Never>?
  @ObservationIgnored var positionDate = Date()
  @ObservationIgnored var chromeTask: Task<Void, Never>?
  init(book: Book, store: StateStore = .shared) {
    self.book = book
    self.store = store
    chapterCounts = Array(repeating: 1, count: book.spine.count)
    chapterOffsets = Array(repeating: nil, count: book.spine.count)
    locator = (store.state(book.key).position?.locator ?? Locator()).clamped(
      chapters: book.spine.count)
    positionDate = store.state(book.key).position?.timestamp ?? .distantPast
    if store === StateStore.shared { SyncFolder.shared.enqueue(book.key) }
    Task { await searchIndex.build(book) }
  }
  var currentPage: Int {
    chapterCounts.prefix(locator.spineIndex).reduce(0, +) + page * columns + 1
  }
  var totalPages: Int { chapterCounts.reduce(0, +) }
  var progress: Double { Double(currentPage) / Double(max(1, totalPages)) }
  var configuration: [String: Any] {
    var config = Appearance.shared.configuration(dark: dark, reduceMotion: reduceMotion)
    config["language"] = book.language
    config["scriptureEnabled"] = ScripturePreferences.shared.linkReferences
    return config
  }
  func close() {
    flushPosition()
    chromeTask?.cancel()
    searchTask?.cancel()
    measureTask?.cancel()
    measurer?.stop()
    footnotes.close()
    scripture.close()
    fileAccess = nil
  }
  func script(_ source: String, _ arguments: [String: Any] = [:]) {
    webView?.callAsyncJavaScript(
      source, arguments: arguments, in: nil, in: .defaultClient, completionHandler: nil)
  }
  func attach(_ view: BookWebView) {
    webView = view
    loadChapter()
  }
  func loadChapter() {
    scripture.close()
    ready = false
    error = nil
    guard book.spine.indices.contains(locator.spineIndex) else { return }
    webView?.load(
      URLRequest(url: BookPath.url(locator.resourcePath ?? book.spine[locator.spineIndex].path)))
  }
  func configure() {
    scheduleMeasurement()
    webView?.underPageBackgroundColor = NSColor(
      hex: Appearance.shared.palette(dark: dark).background)
    guard ready else { return }
    script(
      "reader.configure(config, location)",
      [
        "config": configuration,
        "location": ["progression": locator.progression].merging(pending) { _, new in new },
      ])
    pending = [:]
    highlightSearch()
  }
  func scheduleMeasurement() {
    measureTask?.cancel()
    measureTask = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(300))
      guard !Task.isCancelled, let self, let webView, webView.bounds.width > 0 else { return }
      measurer?.stop()
      chapterOffsets = Array(repeating: nil, count: book.spine.count)
      measurer = PageMeasurer(session: self, size: webView.bounds.size)
    }
  }
  func receive(_ body: [String: Any]) {
    switch body["type"] as? String {
    case "ready":
      ready = true
      configure()
    case "metrics":
      guard ready else { return }
      page = body["page"] as? Int ?? 0
      pageCount = body["count"] as? Int ?? 1
      columns = body["columns"] as? Int ?? 1
      if locator.resourcePath == nil {
        chapterCounts[locator.spineIndex] = body["totalColumns"] as? Int ?? pageCount
      }
      locator.progression = body["progression"] as? Double ?? 0
      snippet = body["snippet"] as? String ?? ""
      visibleStart = body["visibleStart"] as? Double ?? 0
      visibleEnd = body["visibleEnd"] as? Double ?? 1
      positionChanged()
    case "scripture": showScripture(body)
    case "scriptureLeave": scripture.scheduleDismiss()
    case "reading":
      scripture.close()
      markUserMoved()
      scheduleChromeHide()
    case "boundary": turnChapter(body["delta"] as? Int ?? 1)
    case "chrome": revealChrome()
    case "link": handleLink(body)
    case "image": showImage(body)
    case "escape": escape()
    default: break
    }
  }
  private func markUserMoved(_ date: Date = Date()) {
    userMoved = true
    positionDate = date
    if let remote = remotePosition, date > remote.timestamp { remotePosition = nil }
  }
  func turn(_ delta: Int) {
    guard image == nil else { return }
    if ready {
      if delta < 0 && page <= 0 && locator.spineIndex == 0 && locator.resourcePath == nil {
        return
      }
      if delta > 0 && page >= pageCount - 1 && locator.spineIndex >= book.spine.count - 1
        && locator.resourcePath == nil
      {
        return
      }
    }
    markUserMoved()
    script("reader.turn(delta)", ["delta": delta])
    scheduleChromeHide()
  }
  func turnChapter(_ delta: Int) {
    guard image == nil else { return }
    let next = locator.spineIndex + delta
    guard book.spine.indices.contains(next) else { return }
    markUserMoved()
    locator = Locator(spineIndex: next, progression: delta < 0 ? 1 : 0)
    pending = [:]
    loadChapter()
  }
  func jump(
    _ destination: Locator, fragment: String? = nil, offset: Int? = nil, record: Bool = true
  ) {
    if record {
      markUserMoved()
      history.push(locator)
      backPillVisible = true
    }
    let destination = destination.clamped(chapters: book.spine.count)
    let changed =
      destination.spineIndex != locator.spineIndex
      || destination.resourcePath != locator.resourcePath
    locator = destination
    pending = [:]
    if let fragment { pending["fragment"] = fragment }
    if let offset { pending["offset"] = offset }
    if changed { loadChapter() } else { configure() }
    revealChrome()
  }
  func jump(_ entry: TOCEntry) { jumpToResource(entry.path, fragment: entry.fragment) }
  func jumpToResource(_ path: String, fragment: String? = nil) {
    let ext = (path as NSString).pathExtension.lowercased()
    let isHTML =
      book.manifest.values.contains(where: { $0.path == path && $0.mediaType.contains("html") })
      || (["html", "xhtml", "htm", "xht"].contains(ext) && book.archive.contains(path))
    guard isHTML else { return }
    if let i = book.spine.firstIndex(where: { $0.path == path }) {
      jump(Locator(spineIndex: i), fragment: fragment)
    } else {
      jump(Locator(spineIndex: locator.spineIndex, resourcePath: path), fragment: fragment)
    }
  }
  func goBack() {
    guard let target = history.goBack(from: locator) else { return }
    markUserMoved()
    jump(target, record: false)
  }
  func goForward() {
    guard let target = history.goForward(from: locator) else { return }
    markUserMoved()
    jump(target, record: false)
  }
  func showScripture(_ body: [String: Any]) {
    guard ScripturePreferences.shared.linkReferences,
      let raw = body["reference"], let data = try? JSONSerialization.data(withJSONObject: raw),
      let reference = try? JSONDecoder().decode(BibleReference.self, from: data),
      let rect = body["rect"] as? [String: Double], let id = body["id"] as? String
    else { return }
    scripture.show(
      reference: reference, id: id,
      rect: NSRect(
        x: rect["x"] ?? 0, y: rect["y"] ?? 0, width: rect["width"] ?? 1, height: rect["height"] ?? 1
      ), pinned: body["pinned"] as? Bool ?? false,
      originalLink: body["originalLink"] as? [String: Any], session: self)
  }
  func handleLink(_ body: [String: Any]) {
    scripture.close()
    guard let href = body["href"] as? String, let url = URL(string: href) else { return }
    if ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
      NSWorkspace.shared.open(url)
      return
    }
    guard url.scheme == AppIdentity.scheme, url.host == "book",
      let path = try? BookPath.validate(String(url.path.dropFirst()))
    else { return }
    if let fragment = url.fragment?.removingPercentEncoding,
      let note = FootnoteDetector.extract(
        book: book, path: path, fragment: fragment, linkType: body["linkType"] as? String ?? "",
        superscript: body["superscript"] as? Bool ?? false, label: body["label"] as? String ?? "",
        sourcePath: locator.resourcePath ?? book.spine[locator.spineIndex].path,
        sourceFragment: body["sourceFragment"] as? String),
      let r = body["rect"] as? [String: Double]
    {
      footnotes.show(
        note,
        rect: NSRect(
          x: r["x"] ?? 0, y: r["y"] ?? 0, width: r["width"] ?? 10, height: r["height"] ?? 10),
        session: self)
      return
    }
    jumpToResource(path, fragment: url.fragment?.removingPercentEncoding)
  }
  func revealChrome() {
    chromeVisible = true
    scheduleChromeHide()
  }
  func scheduleChromeHide() {
    chromeTask?.cancel()
    guard !chromePinned, !editingSearch, image == nil else { return }
    chromeTask = Task {
      try? await Task.sleep(for: .seconds(3))
      if !Task.isCancelled {
        chromeVisible = false
        backPillVisible = false
      }
    }
  }
  func positionChanged() {
    saveTask?.cancel()
    saveTask = Task {
      try? await Task.sleep(for: .milliseconds(500))
      if !Task.isCancelled { flushPosition() }
    }
  }
  func flushPosition() {
    saveTask?.cancel()
    store.updatePosition(locator, key: book.key, date: positionDate)
  }
  var bookmarks: [Bookmark] {
    store.state(book.key).bookmarks.sorted {
      ($0.locator.spineIndex, $0.locator.progression) < (
        $1.locator.spineIndex, $1.locator.progression
      )
    }
  }
  var currentBookmark: Bookmark? {
    bookmarks.first { bookmark in
      let at = bookmark.locator
      let inVisibleRange =
        visibleEnd >= 1
        ? (at.progression >= visibleStart - 0.000001 && at.progression <= 1.0)
        : (at.progression >= visibleStart - 0.000001 && at.progression < visibleEnd)
      return at.spineIndex == locator.spineIndex && at.resourcePath == locator.resourcePath
        && (inVisibleRange || abs(at.progression - locator.progression) < 0.000001)
    }
  }
  func pageNumber(_ location: Locator) -> Int {
    let location = location.clamped(chapters: book.spine.count)
    let index = location.spineIndex
    let chapterPage: Int
    if let offsets = chapterOffsets[index] {
      chapterPage = max(
        0, (offsets.lastIndex(where: { $0 <= location.progression + 0.000001 }) ?? 0))
    } else {
      chapterPage = Locator.page(progression: location.progression, count: chapterCounts[index])
    }
    return chapterCounts.prefix(index).reduce(0, +) + chapterPage + 1
  }
  func toggleBookmark() {
    if let existing = currentBookmark {
      removeBookmark(existing.id)
      return
    }
    var state = store.state(book.key)
    state.bookmarks.append(
      Bookmark(
        locator: locator, chapterTitle: book.chapterTitle(locator.spineIndex), snippet: snippet))
    store.save(state, key: book.key)
    revealChrome()
  }
  func removeBookmark(_ id: UUID) {
    var state = store.state(book.key)
    state.bookmarks.removeAll { $0.id == id }
    state.tombstones.append(BookmarkTombstone(id: id, deleted: Date()))
    store.save(state, key: book.key)
  }
  func startSearch(_ query: String? = nil) {
    sidebarVisible = true
    sidebarTab = .search
    revealChrome()
    if let query {
      searchQuery = query
      search()
    }
  }
  func search() {
    searchTask?.cancel()
    guard !searchQuery.isEmpty else {
      searchHits = []
      searching = false
      highlightSearch()
      return
    }
    searching = true
    let query = searchQuery
    searchTask = Task {
      try? await Task.sleep(for: .milliseconds(120))
      guard !Task.isCancelled else { return }
      await searchIndex.build(book)
      let hits = await searchIndex.search(query)
      guard !Task.isCancelled else { return }
      searchHits = hits
      searching = false
      highlightSearch()
    }
  }
  func highlightSearch() { script("reader.highlight(query)", ["query": searchQuery]) }
  func jumpToHit(_ hit: SearchHit) {
    selectedHit = hit.id
    jump(Locator(spineIndex: hit.spineIndex, progression: hit.progression), offset: hit.offset)
  }
  func nextMatch(_ delta: Int) {
    guard !searchHits.isEmpty else { return }
    let index =
      selectedHit.flatMap { id in searchHits.firstIndex { $0.id == id } } ?? (delta > 0 ? -1 : 0)
    jumpToHit(searchHits[(index + delta + searchHits.count) % searchHits.count])
  }
  func clearSearch() {
    searchTask?.cancel()
    searchQuery = ""
    searchHits = []
    selectedHit = nil
    searching = false
    highlightSearch()
  }
  func checkRemotePosition() {
    guard let position = store.state(book.key).position, position.timestamp > positionDate
    else { return }
    if !userMoved && position.timestamp < openedAt {
      jump(position.locator, record: false)
      positionDate = position.timestamp
    } else if position.locator != locator {
      remotePosition = position
    }
  }
  func continueRemote() {
    guard let position = remotePosition else { return }
    remotePosition = nil
    let nextDate = max(Date(), position.timestamp.addingTimeInterval(0.001))
    jump(position.locator)
    positionDate = nextDate
  }
  func showImage(_ body: [String: Any]) {
    var data: Data?
    if let src = body["src"] as? String, let url = URL(string: src),
      url.scheme == AppIdentity.scheme, url.host == "book",
      let path = try? BookPath.validate(String(url.path.dropFirst()))
    {
      data = try? book.archive.read(path)
    } else if let svg = body["svg"] as? String, !svg.isEmpty {
      data = Data(svg.utf8)
    } else if let src = body["src"] as? String, src.hasPrefix("data:image/"),
      let comma = src.firstIndex(of: ",")
    {
      data = Data(
        base64Encoded: String(src[src.index(after: comma)...]),
        options: .ignoreUnknownCharacters)
    }
    if let data, let nsImage = NSImage(data: data) { image = ReaderImage(image: nsImage) }
  }
  func escape() {
    if scripture.isShown {
      scripture.close()
      return
    }
    if image != nil {
      image = nil
      return
    }
    footnotes.close()
    clearSearch()
    sidebarVisible = false
  }
}
enum SidebarTab: String, CaseIterable {
  case contents = "Contents"
  case bookmarks = "Bookmarks"
  case search = "Search"
}
