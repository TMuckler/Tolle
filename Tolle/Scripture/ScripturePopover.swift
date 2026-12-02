import AppKit
import SwiftUI

@MainActor @Observable final class ScripturePassage {
  let reference: BibleReference
  let catalog: BibleVerseCatalog
  var translation: BibleTranslation {
    didSet {
      if translation != oldValue {
        verses = []
        loading = true
        error = nil
      }
    }
  }
  var expanded = false
  var verses: [ScriptureVerse] = []
  var error: String?
  var loading = true
  private let store: BibleStore

  init(
    reference: BibleReference, catalog: BibleVerseCatalog, translation: BibleTranslation,
    store: BibleStore = .shared
  ) {
    self.reference = reference
    self.catalog = catalog
    self.translation = translation
    self.store = store
  }
  var bookName: String { catalog.books[reference.bookID]?.name ?? reference.bookID }
  var title: String { reference.label(bookName: bookName) }
  var visibleVerses: [ScriptureVerse] {
    reference.isChapterOnly && !expanded ? Array(verses.prefix(5)) : verses
  }
  var canExpand: Bool { reference.isChapterOnly && !expanded && verses.count > 5 }
  func missingMessage(_ verse: ScriptureVerse) -> String {
    "\(bookName) \(verse.address.chapter):\(verse.address.verse) is not included in the \(translation.rawValue)."
  }
  func alternatives(for verse: ScriptureVerse) -> [BibleTranslation] {
    TranslationLibrary.shared.available.filter {
      $0 != translation && catalog.available($0, bookID: reference.bookID, address: verse.address)
    }
  }
  var copyText: String {
    visibleVerses.map { verse in
      verse.text.map { "\(verse.address.verse) \($0)" } ?? missingMessage(verse)
    }.joined(separator: "\n") + "\n\n\(title) (\(translation.rawValue))"
  }
  func load() async {
    let requested = translation
    loading = true
    error = nil
    do {
      let result = try await store.passage(reference, translation: requested, catalog: catalog)
      guard !Task.isCancelled, translation == requested else { return }
      verses = result
      loading = false
    } catch {
      guard !Task.isCancelled, translation == requested else { return }
      verses = []
      self.error = "The \(requested.rawValue) text couldn't be loaded."
      loading = false
    }
  }
}

@MainActor final class ScripturePresenter: NSObject, NSPopoverDelegate {
  private(set) var passage: ScripturePassage?
  private(set) var isPinned = false
  var isShown: Bool { popover?.isShown == true }
  private var popover: NSPopover?
  private var sourceID: String?
  private var pointerInside = false
  private var menuTracking = false
  private var dismissTask: Task<Void, Never>?
  private var menuTokens: [NSObjectProtocol] = []

  override init() {
    super.init()
    menuTokens.append(
      NotificationCenter.default.addObserver(
        forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.menuTracking = true
          self?.dismissTask?.cancel()
        }
      })
    menuTokens.append(
      NotificationCenter.default.addObserver(
        forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.menuTracking = false
          self?.scheduleDismiss()
        }
      })
  }
  isolated deinit { for token in menuTokens { NotificationCenter.default.removeObserver(token) } }

  func show(
    reference: BibleReference, id: String, rect: NSRect, pinned: Bool, originalLink: [String: Any]?,
    session: ReaderSession
  ) {
    if isShown, sourceID == id {
      if pinned { pin() }
      dismissTask?.cancel()
      return
    }
    if isShown, isPinned, !pinned { return }
    guard let web = session.webView, web.window != nil,
      let catalog = TranslationLibrary.shared.catalog, catalog.addresses(for: reference) != nil
    else { return }
    close()
    session.footnotes.close()
    let passage = ScripturePassage(
      reference: reference, catalog: catalog,
      translation: TranslationLibrary.shared.available.contains(
        ScripturePreferences.shared.defaultTranslation)
        ? ScripturePreferences.shared.defaultTranslation : .kjv)
    self.passage = passage
    sourceID = id
    isPinned = pinned
    let popover = NSPopover()
    popover.behavior = .transient
    popover.animates = !session.reduceMotion
    popover.delegate = self
    popover.contentSize = NSSize(width: 420, height: 190)
    popover.contentViewController = NSHostingController(
      rootView: ScripturePopoverContent(
        passage: passage, session: session, presenter: self, originalLink: originalLink))
    self.popover = popover
    popover.show(relativeTo: rect, of: web, preferredEdge: .maxY)
  }
  func resize(height: CGFloat) { popover?.contentSize = NSSize(width: 420, height: height) }
  func pin() {
    isPinned = true
    dismissTask?.cancel()
  }
  func pointerChanged(_ inside: Bool) {
    pointerInside = inside
    if inside { dismissTask?.cancel() } else { scheduleDismiss() }
  }
  func scheduleDismiss() {
    dismissTask?.cancel()
    guard isShown, !isPinned, !pointerInside, !menuTracking else { return }
    dismissTask = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(240))
      guard !Task.isCancelled, let self, !isPinned, !pointerInside, !menuTracking else { return }
      close()
    }
  }
  func close() {
    dismissTask?.cancel()
    popover?.close()
    popover = nil
    passage = nil
    sourceID = nil
    pointerInside = false
    isPinned = false
  }
  func popoverDidClose(_ notification: Notification) {
    guard notification.object as? NSPopover === popover else { return }
    dismissTask?.cancel()
    passage = nil
    sourceID = nil
    isPinned = false
    pointerInside = false
  }
}

private struct ScripturePopoverContent: View {
  @Bindable var passage: ScripturePassage
  let session: ReaderSession
  let presenter: ScripturePresenter
  let originalLink: [String: Any]?
  private var palette: Palette { Appearance.shared.palette(dark: session.dark) }

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      HStack(alignment: .firstTextBaseline, spacing: 12) {
        Text(passage.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
        Spacer(minLength: 0)
        Menu {
          Picker("Translation", selection: $passage.translation) {
            ForEach(TranslationLibrary.shared.available) { translation in
              Text(translation.rawValue).tag(translation)
            }
          }.pickerStyle(.inline)
        } label: {
          Text(passage.translation.rawValue)
        }
        .menuStyle(.borderlessButton).fixedSize()
        .accessibilityLabel("Bible translation").accessibilityValue(passage.translation.rawValue)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          if passage.loading {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity)
          } else if let error = passage.error {
            Text(error).font(.callout)
          } else {
            ForEach(passage.visibleVerses) { verse in
              if let text = verse.text {
                Text(
                  "\(Text(String(verse.address.verse)).font(.system(size: 10)).baselineOffset(5)) \(text)"
                )
                .font(passageFont).lineSpacing(4).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("Verse \(verse.address.verse). \(text)")
              } else {
                VStack(alignment: .leading, spacing: 7) {
                  Text(passage.missingMessage(verse)).font(.system(size: 13)).foregroundStyle(
                    secondary)
                  HStack(spacing: 14) {
                    ForEach(passage.alternatives(for: verse)) { translation in
                      Button(translation.rawValue) {
                        presenter.pin()
                        passage.translation = translation
                      }
                    }
                  }.buttonStyle(.link).font(.system(size: 12))
                }
              }
            }
            if passage.canExpand {
              Button("Show whole chapter") {
                presenter.pin()
                passage.expanded = true
              }
              .buttonStyle(.link).font(.system(size: 12))
            }
          }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 4)
      }
      HStack {
        if let originalLink {
          Button("Open book’s link") {
            presenter.close()
            session.handleLink(originalLink)
          }
          .buttonStyle(.link).font(.system(size: 12))
        }
        Spacer()
        Button {
          presenter.pin()
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(passage.copyText, forType: .string)
        } label: {
          Label("Copy", systemImage: "doc.on.doc")
        }
        .buttonStyle(.borderless).font(.system(size: 12))
        .disabled(passage.loading || passage.error != nil).help("Copy passage and reference")
      }
    }
    .padding(20).frame(width: 420, height: preferredHeight)
    .foregroundStyle(Color(hex: palette.text), secondary)
    .background(Color(hex: palette.popover))
    .preferredColorScheme(palette.dark ? .dark : .light)
    .task(id: passage.translation) { await passage.load() }
    .onChange(of: passage.translation) { presenter.pin() }
    .onChange(of: preferredHeight) { _, height in presenter.resize(height: height) }
    .onAppear { presenter.resize(height: preferredHeight) }
    .onHover { presenter.pointerChanged($0) }
    .simultaneousGesture(TapGesture().onEnded { presenter.pin() })
    .onExitCommand { presenter.close() }
  }
  private var preferredHeight: CGFloat {
    guard !passage.loading, passage.error == nil else { return 190 }
    let size = min(22, max(16, Appearance.shared.size - 1))
    let font: NSFont
    switch Appearance.shared.font {
    case .charter:
      font = NSFont(name: "Charter", size: size) ?? NSFont.systemFont(ofSize: size)
    case .georgia:
      font = NSFont(name: "Georgia", size: size) ?? NSFont.systemFont(ofSize: size)
    case .system:
      font = NSFont.systemFont(ofSize: size)
    default:
      let descriptor = NSFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif)
      font =
        descriptor.flatMap { NSFont(descriptor: $0, size: size) }
        ?? NSFont.systemFont(ofSize: size)
    }
    func height(_ text: String, font: NSFont) -> CGFloat {
      ceil(
        (text as NSString).boundingRect(
          with: NSSize(width: 376, height: 10000),
          options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font]
        ).height)
    }
    var body: CGFloat = 0
    for verse in passage.visibleVerses {
      if let text = verse.text {
        let measured = height("\(verse.address.verse) \(text)", font: font)
        body += measured + max(0, ceil(measured / (font.ascender - font.descender)) - 1) * 4
      } else {
        body += height(passage.missingMessage(verse), font: .systemFont(ofSize: 13)) + 26
      }
    }
    body += CGFloat(max(0, passage.visibleVerses.count - 1)) * 12
    if passage.canExpand { body += 28 }
    return min(340, max(170, ceil(body + 104)))
  }
  private var secondary: Color { Color(hex: palette.secondary) }
  private var passageFont: Font {
    let size = min(22, max(16, Appearance.shared.size - 1))
    switch Appearance.shared.font {
    case .charter: return .custom("Charter", size: size)
    case .georgia: return .custom("Georgia", size: size)
    case .system: return .system(size: size)
    default: return .system(size: size, design: .serif)
    }
  }
}
