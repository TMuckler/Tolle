import UniformTypeIdentifiers
import WebKit

@MainActor final class BookSchemeHandler: NSObject, WKURLSchemeHandler {
  let book: Book
  init(book: Book) { self.book = book }
  func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
    guard let url = task.request.url, url.scheme == AppIdentity.scheme, url.host == "book" else {
      task.didFailWithError(URLError(.unsupportedURL))
      return
    }
    do {
      let path = try BookPath.validate(String(url.path.dropFirst()))
      var data = try book.archive.read(path)
      let type =
        book.manifest.values.first(where: { $0.path == path })?.mediaType ?? UTType(
          filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
      let html = type.contains("html")
      var responseMime = html ? "text/html" : type
      if html,
        var source = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
      {
        // Book scripts, event handlers, remote CSS/images/fonts, frames and form submissions cannot execute.
        let policy =
          "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src \(AppIdentity.scheme): data:; style-src \(AppIdentity.scheme): 'unsafe-inline'; font-src \(AppIdentity.scheme): data:; script-src 'none'; connect-src 'none'; frame-src 'none'; media-src 'none'; form-action 'none'; base-uri 'none'\"/>"
        if let selfClosingHead = source.range(
          of: "<head\\s*/>", options: [.regularExpression, .caseInsensitive])
        {
          source.replaceSubrange(selfClosingHead, with: "<head>\(policy)</head>")
        } else if let head = source.range(
          of: "<head(?:\\s[^>]*)?>", options: [.regularExpression, .caseInsensitive])
        {
          source.insert(contentsOf: policy, at: head.upperBound)
        } else if let body = source.range(
          of: "<body(?:\\s[^>]*)?>", options: [.regularExpression, .caseInsensitive])
        {
          source.insert(contentsOf: "<head>\(policy)</head>", at: body.lowerBound)
        } else {
          source = policy + source
        }
        let rewritten = Data(source.utf8)
        if type.contains("xhtml") {
          let parser = XMLParser(data: rewritten)
          parser.shouldResolveExternalEntities = false
          if parser.parse() { responseMime = "application/xhtml+xml" }
        }
        data = rewritten
      }
      task.didReceive(
        URLResponse(
          url: url, mimeType: responseMime, expectedContentLength: data.count,
          textEncodingName: html || type.contains("css") ? "utf-8" : nil))
      task.didReceive(data)
      task.didFinish()
    } catch { task.didFailWithError(error) }
  }
  func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}
