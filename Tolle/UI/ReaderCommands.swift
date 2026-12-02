import AppKit
import SwiftUI

struct ReaderSessionKey: FocusedValueKey { typealias Value = ReaderSession }
extension FocusedValues {
  var reader: ReaderSession? {
    get { self[ReaderSessionKey.self] }
    set { self[ReaderSessionKey.self] = newValue }
  }
}
struct ReaderCommands: Commands {
  @FocusedValue(\.reader) private var session
  var body: some Commands {
    CommandGroup(replacing: .pasteboard) {
      Button("Cut") { NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil) }
        .keyboardShortcut("x")
      Button("Copy") {
        if let responder = NSApp.keyWindow?.firstResponder as? NSView,
          let web = session?.webView,
          responder === web || responder.isDescendant(of: web)
        {
          web.copyPlain(nil)
        } else {
          NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)
        }
      }.keyboardShortcut("c")
      Button("Paste") { NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil) }
        .keyboardShortcut("v")
      Button("Delete") { NSApp.sendAction(#selector(NSText.delete(_:)), to: nil, from: nil) }
      Button("Select All") { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
        .keyboardShortcut("a")
    }
    CommandGroup(after: .textEditing) {
      Button("Look Up Selection") {
        NSApp.sendAction(#selector(NSResponder.quickLookPreviewItems(_:)), to: nil, from: nil)
      }.keyboardShortcut("d", modifiers: [.command, .control]).disabled(session == nil)
      Divider()
      Button("Find in Book…") { session?.startSearch() }.keyboardShortcut("f").disabled(
        session == nil)
      Button("Next Match") { session?.nextMatch(1) }.keyboardShortcut("g").disabled(
        session?.searchHits.isEmpty ?? true)
      Button("Previous Match") { session?.nextMatch(-1) }.keyboardShortcut(
        "g", modifiers: [.command, .shift]
      ).disabled(session?.searchHits.isEmpty ?? true)
      Button("Clear Search") { session?.clearSearch() }.disabled(
        session?.searchQuery.isEmpty ?? true)
    }
    CommandGroup(after: .toolbar) {
      Button("Toggle Sidebar") {
        session?.sidebarVisible.toggle()
        session?.revealChrome()
      }.keyboardShortcut("s", modifiers: [.command, .control]).disabled(session == nil)
      Button("Contents") { show(.contents) }.keyboardShortcut("1").disabled(session == nil)
      Button("Bookmarks") { show(.bookmarks) }.keyboardShortcut("2").disabled(session == nil)
      Button("Search") { session?.startSearch() }.keyboardShortcut("3").disabled(session == nil)
      Divider()
      Button("Bigger Text / Zoom In") {
        if let session, session.image != nil {
          session.imageZoomDelta += 1
        } else {
          Appearance.shared.changeSize(1)
        }
      }.keyboardShortcut("+")
      Button("Smaller Text / Zoom Out") {
        if let session, session.image != nil {
          session.imageZoomDelta -= 1
        } else {
          Appearance.shared.changeSize(-1)
        }
      }.keyboardShortcut("-")
      Button("Actual Text Size") { Appearance.shared.size = 19 }.keyboardShortcut("0")
      Divider()
      Button("Single Page") { Appearance.shared.layout = .single }.keyboardShortcut(
        "1", modifiers: [.command, .option])
      Button("Two Pages") { Appearance.shared.layout = .spread }.keyboardShortcut(
        "2", modifiers: [.command, .option])
      Button("Automatic Layout") { Appearance.shared.layout = .auto }.keyboardShortcut(
        "0", modifiers: [.command, .option])
    }
    CommandMenu("Go") {
      Button("Previous Page") { session?.turn(-1) }
        .disabled(session == nil || session?.editingSearch == true || session?.image != nil)
      Button("Next Page") { session?.turn(1) }
        .disabled(session == nil || session?.editingSearch == true || session?.image != nil)
      Divider()
      Button("Previous Chapter") { session?.turnChapter(-1) }.keyboardShortcut(
        .leftArrow, modifiers: [.command]
      ).disabled(session == nil || session?.editingSearch == true || session?.image != nil)
      Button("Next Chapter") { session?.turnChapter(1) }.keyboardShortcut(
        .rightArrow, modifiers: [.command]
      ).disabled(session == nil || session?.editingSearch == true || session?.image != nil)
      Divider()
      Button("Back") { session?.goBack() }.keyboardShortcut("[").disabled(
        session?.history.back.isEmpty ?? true)
      Button("Forward") { session?.goForward() }.keyboardShortcut("]").disabled(
        session?.history.forward.isEmpty ?? true)
      Divider()
      Button("Toggle Bookmark") { session?.toggleBookmark() }.keyboardShortcut("d").disabled(
        session == nil)
    }
  }
  private func show(_ tab: SidebarTab) {
    session?.sidebarTab = tab
    session?.sidebarVisible = true
    session?.revealChrome()
  }
}
