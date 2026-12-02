import AppKit
import SwiftUI

struct WindowBridge: NSViewRepresentable {
  let session: ReaderSession
  let showChrome: Bool
  let background: String
  func makeNSView(context: Context) -> Probe {
    let view = Probe()
    view.session = session
    return view
  }
  func updateNSView(_ view: Probe, context: Context) {
    guard let window = view.window else { return }
    window.backgroundColor = NSColor(hex: background)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = showChrome ? .visible : .hidden
    window.toolbarStyle = .unified
    window.title = session.book.title
    if window.toolbar?.isVisible != true { window.toolbar?.isVisible = true }
  }
  @MainActor final class Probe: NSView {
    weak var session: ReaderSession?
    var tokens: [NSObjectProtocol] = []
    var keyMonitor: Any?
    var pointerMonitor: Any?
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard let window, let session, tokens.isEmpty else { return }
      // Let document-window restoration finish before replacing a legacy landscape default.
      DispatchQueue.main.async { [weak window, weak session] in
        guard let window else { return }
        if let session {
          ReaderWindowSizing.configure(window, bookKey: session.book.key)
          if let webView = session.webView { window.makeFirstResponder(webView) }
        }
      }
      window.title = session.book.title
      window.titlebarAppearsTransparent = true
      window.backgroundColor = NSColor(
        hex: Appearance.shared.palette(dark: session.dark).background)
      window.toolbarStyle = .unified
      tokens.append(
        NotificationCenter.default.addObserver(
          forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak session] _ in MainActor.assumeIsolated { session?.close() } })
      tokens.append(
        NotificationCenter.default.addObserver(
          forName: .readerWillQuit, object: nil, queue: .main
        ) { [weak session] _ in
          MainActor.assumeIsolated {
            session?.flushPosition()
          }
        })
      tokens.append(
        NotificationCenter.default.addObserver(
          forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak session] _ in MainActor.assumeIsolated { session?.flushPosition() } })
      window.acceptsMouseMovedEvents = true
      pointerMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) {
        [weak window, weak session] event in
        if let window, let session, window.isMainWindow {
          let pointer = NSEvent.mouseLocation
          if window.frame.contains(pointer), pointer.y >= window.frame.maxY - 85 {
            session.revealChrome()
          }
        }
        return event
      }
      keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
        [weak self, weak window, weak session] event in
        guard let self, let window, let session, event.window === window,
          self.handlePageTurnKey(event, in: window, session: session)
        else { return event }
        return nil
      }
    }
    private func handlePageTurnKey(
      _ event: NSEvent, in window: NSWindow, session: ReaderSession
    ) -> Bool {
      guard !session.editingSearch, session.image == nil, !session.scripture.isShown,
        session.footnotes.currentNote == nil
      else { return false }
      let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
      guard flags.isEmpty || (event.keyCode == 49 && flags == [.shift]) else { return false }
      let delta: Int?
      switch event.keyCode {
      case 123, 116:  // Left arrow, Page Up
        delta = -1
      case 124, 121:  // Right arrow, Page Down
        delta = 1
      case 49:  // Space / Shift-Space
        delta = flags == [.shift] ? -1 : 1
      default:
        delta = nil
      }
      guard let delta else { return false }
      if let responder = window.firstResponder as? NSView {
        if let webView = session.webView,
          responder === webView || responder.isDescendant(of: webView)
        {
          return false  // Handled by reader.js keydown listener.
        }
        if responder is NSTextView || responder is NSTextField || responder is NSTableView
          || responder is NSButton || responder is NSSegmentedControl
        {
          return false
        }
      }
      session.turn(delta)
      return true
    }
    isolated deinit {
      for token in tokens { NotificationCenter.default.removeObserver(token) }
      if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
      if let pointerMonitor { NSEvent.removeMonitor(pointerMonitor) }
    }
  }
}
