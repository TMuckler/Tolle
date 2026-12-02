import WebKit

/// Reuses one offscreen renderer with exactly the visible reader's dimensions and configuration.
@MainActor final class PageMeasurer: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
  weak var session: ReaderSession?
  private var web: WKWebView?
  private var index = 0
  private var generation = UUID()
  private var navigation: WKNavigation?
  private var measuring = false
  private let timeout: Duration
  private var timeoutTask: Task<Void, Never>?
  init(
    session: ReaderSession, size: NSSize, timeout: Duration = .seconds(5),
    schemeHandler: (any WKURLSchemeHandler)? = nil
  ) {
    self.timeout = timeout
    super.init()
    self.session = session
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.defaultWebpagePreferences.allowsContentJavaScript = false
    config.preferences.isFraudulentWebsiteWarningEnabled = false
    config.setURLSchemeHandler(
      schemeHandler ?? BookSchemeHandler(book: session.book), forURLScheme: AppIdentity.scheme)
    if let url = Bundle.main.url(forResource: "reader", withExtension: "js"),
      let source = try? String(contentsOf: url, encoding: .utf8)
    {
      config.userContentController.addUserScript(
        WKUserScript(
          source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient)
      )
    }
    config.userContentController.add(self, contentWorld: .defaultClient, name: "reader")
    web = WKWebView(frame: NSRect(origin: .zero, size: size), configuration: config)
    web?.navigationDelegate = self
    load()
  }
  func stop() {
    generation = UUID()
    timeoutTask?.cancel()
    timeoutTask = nil
    navigation = nil
    web?.stopLoading()
    web?.configuration.userContentController.removeScriptMessageHandler(
      forName: "reader", contentWorld: .defaultClient)
    web = nil
  }
  private func load() {
    timeoutTask?.cancel()
    guard web != nil, let session, session.book.spine.indices.contains(index) else {
      stop()
      return
    }
    generation = UUID()
    measuring = false
    let current = generation
    let timeout = timeout
    timeoutTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: timeout)
      guard !Task.isCancelled, let self, current == self.generation else {
        return
      }
      self.advance(current)
    }
    navigation = web?.load(URLRequest(url: BookPath.url(session.book.spine[index].path)))
  }
  func userContentController(
    _ controller: WKUserContentController, didReceive message: WKScriptMessage
  ) {
    guard let body = message.body as? [String: Any], let session, let web else { return }
    if body["type"] as? String == "ready" {
      guard !measuring, navigation != nil,
        message.frameInfo.request.url == BookPath.url(session.book.spine[index].path)
      else { return }
      measuring = true
      let current = generation
      let chapter = index
      web.callAsyncJavaScript(
        "reader.configure(config,{progression:0});return reader.measure()",
        arguments: ["config": session.configuration], in: nil, in: .defaultClient
      ) { [weak self] result in
        guard let self, current == self.generation, let session = self.session else { return }
        if case .success(let value) = result, let offsets = value as? [Double], !offsets.isEmpty {
          session.chapterOffsets[chapter] = offsets
          session.chapterCounts[chapter] = offsets.count
        }
        self.advance(current)
      }
    }
  }
  private func advance(_ expectedGeneration: UUID) {
    guard expectedGeneration == generation else { return }
    // Invalidate callbacks before cancelling the old load or starting another chapter.
    generation = UUID()
    navigation = nil
    timeoutTask?.cancel()
    index += 1
    let current = generation
    Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(15))
      guard let self, current == self.generation else { return }
      self.load()
    }
  }
  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
  ) { decisionHandler(action.request.url?.scheme == AppIdentity.scheme ? .allow : .cancel) }
  func webView(
    _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: any Error
  ) {
    guard let navigation, navigation === self.navigation else { return }
    advance(generation)
  }
  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error)
  {
    guard let navigation, navigation === self.navigation else { return }
    advance(generation)
  }
}
