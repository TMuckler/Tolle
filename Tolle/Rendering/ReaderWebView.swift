import SwiftUI
import WebKit

@MainActor final class BookWebView: WKWebView {
  weak var session: ReaderSession?
  override func scrollWheel(with event: NSEvent) {
    if !event.momentumPhase.isEmpty { return }
    if event.phase == .began {
      swipeAmount = 0
      turned = false
    }
    if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) {
      if event.phase.isEmpty {
        session?.turn(event.scrollingDeltaX < 0 ? 1 : -1)
        return
      }
      swipeAmount += event.scrollingDeltaX
      if !turned && abs(swipeAmount) > 65 {
        session?.turn(swipeAmount < 0 ? 1 : -1)
        turned = true
      }
      if event.phase == .ended || event.phase == .cancelled {
        turned = false
        swipeAmount = 0
      }
    } else {
      super.scrollWheel(with: event)
    }
  }
  override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
    let lookup = menu.items.first { $0.title.hasPrefix("Look Up") }
    menu.removeAllItems()
    let copy = NSMenuItem(title: "Copy", action: #selector(copyPlain(_:)), keyEquivalent: "")
    copy.target = self
    menu.addItem(copy)
    if let lookup { menu.addItem(lookup) }
    let search = NSMenuItem(
      title: "Search in Book", action: #selector(searchInBook(_:)), keyEquivalent: "")
    search.target = self
    menu.addItem(search)
    let google = NSMenuItem(
      title: "Search with Google", action: #selector(searchGoogle(_:)), keyEquivalent: "")
    google.target = self
    menu.addItem(google)
  }
  func selectedText(_ completion: @escaping @MainActor (String) -> Void) {
    callAsyncJavaScript("return reader.selection()", arguments: [:], in: nil, in: .defaultClient) {
      result in
      if case .success(let value) = result { completion(value as? String ?? "") }
    }
  }
  @objc func copyPlain(_ sender: Any?) {
    selectedText { text in
      guard !text.isEmpty else { return }
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(text, forType: .string)
    }
  }
  @objc private func searchInBook(_ sender: Any?) {
    selectedText { [weak self] text in if !text.isEmpty { self?.session?.startSearch(text) } }
  }
  @objc private func searchGoogle(_ sender: Any?) {
    selectedText { text in
      guard !text.isEmpty else { return }
      var components = URLComponents(string: "https://www.google.com/search")!
      components.queryItems = [URLQueryItem(name: "q", value: text)]
      if let url = components.url { NSWorkspace.shared.open(url) }
    }
  }
  override func setFrameSize(_ newSize: NSSize) {
    let old = frame.size
    super.setFrameSize(newSize)
    if old != newSize { session?.scheduleMeasurement() }
  }
  private var swipeAmount: CGFloat = 0
  private var turned = false
  override func swipe(with event: NSEvent) {
    if event.deltaX != 0 { session?.turn(event.deltaX < 0 ? 1 : -1) }
  }
}
struct ReaderWebView: NSViewRepresentable {
  let session: ReaderSession
  func makeCoordinator() -> Coordinator { Coordinator(session) }
  func makeNSView(context: Context) -> BookWebView {
    Self.makeWebView(session: session, coordinator: context.coordinator)
  }
  static func makeWebView(session: ReaderSession, coordinator: Coordinator) -> BookWebView {
    let config = WKWebViewConfiguration()
    config.setURLSchemeHandler(
      BookSchemeHandler(book: session.book), forURLScheme: AppIdentity.scheme)
    config.websiteDataStore = .nonPersistent()
    config.defaultWebpagePreferences.allowsContentJavaScript = false
    config.preferences.isFraudulentWebsiteWarningEnabled = false
    ScriptureScripts.install(in: config)
    if let url = Bundle.main.url(forResource: "reader", withExtension: "js"),
      let script = try? String(contentsOf: url, encoding: .utf8)
    {
      config.userContentController.addUserScript(
        WKUserScript(
          source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient)
      )
    }
    config.userContentController.add(coordinator, contentWorld: .defaultClient, name: "reader")
    let view = BookWebView(frame: .zero, configuration: config)
    view.session = session
    view.navigationDelegate = coordinator
    view.underPageBackgroundColor = NSColor(
      hex: Appearance.shared.palette(dark: session.dark).background)
    view.allowsBackForwardNavigationGestures = false
    session.attach(view)
    return view
  }
  func updateNSView(_ view: BookWebView, context: Context) {
    view.underPageBackgroundColor = NSColor(
      hex: Appearance.shared.palette(dark: session.dark).background)
  }
  static func dismantleNSView(_ view: BookWebView, coordinator: Coordinator) {
    view.configuration.userContentController.removeScriptMessageHandler(
      forName: "reader", contentWorld: .defaultClient)
    view.stopLoading()
  }
  @MainActor final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    let session: ReaderSession
    init(_ session: ReaderSession) { self.session = session }
    func userContentController(
      _ controller: WKUserContentController, didReceive message: WKScriptMessage
    ) {
      let expected =
        session.locator.resourcePath ?? session.book.spine[session.locator.spineIndex].path
      guard message.frameInfo.request.url?.path == "/" + expected else { return }
      if let body = message.body as? [String: Any] { session.receive(body) }
    }
    func webView(
      _ view: WKWebView, decidePolicyFor action: WKNavigationAction,
      decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
      guard let url = action.request.url else {
        decisionHandler(.cancel)
        return
      }
      if url.scheme == AppIdentity.scheme && url.host == "book" {
        if action.navigationType == .linkActivated {
          // Accessibility and WebKit's own link activation can bypass the DOM click handler.
          // Route those jumps through the reader so Back always has a saved location.
          decisionHandler(.cancel)
          session.script("reader.activateLink(href)", ["href": url.absoluteString])
        } else {
          decisionHandler(.allow)
        }
      } else {
        if action.navigationType == .linkActivated
          && ["https", "http", "mailto"].contains(url.scheme ?? "")
        {
          NSWorkspace.shared.open(url)
        }
        decisionHandler(.cancel)
      }
    }
    func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
      session.error = "This chapter couldn't be read. You can continue to another chapter."
    }
    func webView(
      _ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
      withError error: any Error
    ) { session.error = "This chapter couldn't be read. You can continue to another chapter." }
  }
}
