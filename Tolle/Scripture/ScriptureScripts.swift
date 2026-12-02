import Foundation
import WebKit

@MainActor enum ScriptureScripts {
  private static let scripts: String? = {
    guard let matcher = Bundle.main.url(forResource: "scripture-matcher", withExtension: "js"),
      let links = Bundle.main.url(forResource: "scripture-links", withExtension: "js"),
      let first = try? String(contentsOf: matcher, encoding: .utf8),
      let second = try? String(contentsOf: links, encoding: .utf8)
    else { return nil }
    return first + "\n" + second
  }()
  private static func resource(_ name: String) throws -> String {
    let data = try Data(
      contentsOf: ScriptureResources.directory.appendingPathComponent(name + ".json"))
    return String(
      data: try JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: data)),
      encoding: .utf8)!
  }
  private static func index() throws -> String {
    guard let catalog = TranslationLibrary.shared.catalog else {
      throw BookError(message: "Scripture index is unavailable.")
    }
    return String(data: try JSONEncoder().encode(catalog), encoding: .utf8)!
  }
  static var available: Bool {
    scripts != nil && TranslationLibrary.shared.catalog?.books.isEmpty == false
  }
  static func install(in configuration: WKWebViewConfiguration) {
    do {
      guard let scripts else { return }
      let source =
        scripts
        + "\ninstallScriptureLinks(\(try resource("BibleBooks")),\(try index()),\(try resource("ScriptureWordCollisions")));"
      configuration.userContentController.addUserScript(
        WKUserScript(
          source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient)
      )
    } catch { return }
  }
  static func refresh(_ web: WKWebView, catalog: BibleVerseCatalog? = nil) {
    guard let catalog = catalog ?? TranslationLibrary.shared.catalog,
      let data = try? JSONEncoder().encode(catalog),
      let object = try? JSONSerialization.jsonObject(with: data)
    else { return }
    web.callAsyncJavaScript(
      "globalThis.scriptureLinks?.updateIndex(index)", arguments: ["index": object], in: nil,
      in: .defaultClient, completionHandler: nil)
  }
}
