import CryptoKit
import Foundation

struct ManifestItem: Sendable {
  let id: String
  let path: String
  let mediaType: String
  let properties: String
}
struct TOCEntry: Identifiable, Sendable {
  let id: String
  let title: String
  let path: String
  let fragment: String?
  var children: [TOCEntry] = []
}
struct Book: Sendable {
  let key: String
  let title: String
  let author: String
  let language: String
  let identifier: String
  let cover: String?
  let manifest: [String: ManifestItem]
  let spine: [ManifestItem]
  let toc: [TOCEntry]
  let archive: BookArchive
  func chapterTitle(_ index: Int) -> String {
    guard spine.indices.contains(index) else { return title }
    func find(_ nodes: [TOCEntry]) -> String? {
      for node in nodes {
        if node.path == spine[index].path { return node.title }
        if let t = find(node.children) { return t }
      }
      return nil
    }
    return find(toc) ?? "Chapter \(index + 1)"
  }
}

enum EPUBParser {
  static func parse(_ data: Data) throws -> Book {
    let archive = try BookArchive(data: data)
    if archive.contains("META-INF/rights.xml") || archive.contains("rights.xml") {
      throw protectedError
    }
    let container = XMLTree.parse(try archive.read("META-INF/container.xml"))
    guard let opfReference = container.first("rootfile")?.attributes["full-path"] else {
      throw BookError(message: "The book's package could not be found.")
    }
    let opfPath = try BookPath.resolve(opfReference)
    let opf = XMLTree.parse(try archive.read(opfPath))
    guard let package = opf.first("package") else {
      throw BookError(message: "The book's package could not be read.")
    }
    let metadata = package.first("metadata")
    if metadata?.all("meta").contains(where: {
      $0.attributes["property"] == "rendition:layout" && $0.text == "pre-paginated"
    }) == true
      || package.all("itemref").contains(where: {
        ($0.attributes["properties"] ?? "").contains("rendition:layout-pre-paginated")
      })
    {
      throw BookError(
        message:
          "This book uses a fixed page layout, which \(AppIdentity.name) doesn't support yet.")
    }
    let identifier =
      metadata?.all("identifier").first(where: {
        $0.attributes["id"] == package.attributes["unique-identifier"]
      })?.text ?? metadata?.first("identifier")?.text ?? ""
    var fonts: [String: String] = [:]
    if archive.contains("META-INF/encryption.xml") {
      let enc = XMLTree.parse(try archive.read("META-INF/encryption.xml"))
      for node in enc.all("EncryptedData") {
        let algorithm = node.first("EncryptionMethod")?.attributes["Algorithm"] ?? ""
        guard
          ["http://www.idpf.org/2008/embedding", "http://ns.adobe.com/pdf/enc#RC"].contains(
            algorithm), let uri = node.first("CipherReference")?.attributes["URI"]
        else { throw protectedError }
        fonts[try BookPath.resolve(uri)] = algorithm
      }
    }
    archive.configureFonts(fonts, identifier: identifier)
    var manifest: [String: ManifestItem] = [:]
    for node in package.first("manifest")?.all("item") ?? [] {
      guard let id = node.attributes["id"], let href = node.attributes["href"],
        let path = try? BookPath.resolve(href, relativeTo: opfPath)
      else { continue }
      manifest[id] = ManifestItem(
        id: id, path: path, mediaType: node.attributes["media-type"] ?? "",
        properties: node.attributes["properties"] ?? "")
    }
    for path in fonts.keys {
      let mime = manifest.values.first(where: { $0.path == path })?.mediaType ?? ""
      guard
        mime.hasPrefix("font/") || mime.contains("font")
          || ["otf", "ttf", "woff", "woff2"].contains((path as NSString).pathExtension.lowercased())
      else { throw protectedError }
    }
    let spineNode = package.first("spine")
    let spine = (spineNode?.all("itemref") ?? []).compactMap {
      manifest[$0.attributes["idref"] ?? ""]
    }
    guard !spine.isEmpty else { throw BookError(message: "This book has no readable chapters.") }
    var toc: [TOCEntry] = []
    if let nav = manifest.values.first(where: {
      $0.properties.split(separator: " ").contains("nav")
    }), let bytes = try? archive.read(nav.path) {
      let tree = XMLTree.parse(bytes, tolerantHTML: true)
      if let node = tree.all("nav").first(where: {
        ($0.attribute("type") ?? "").split(separator: " ").contains("toc")
      }) ?? tree.first("nav"), let ol = node.first("ol") {
        toc = parseNav(ol, base: nav.path)
      }
    }
    if toc.isEmpty,
      let ncx = manifest[spineNode?.attributes["toc"] ?? ""]
        ?? manifest.values.first(where: { $0.mediaType == "application/x-dtbncx+xml" }),
      let bytes = try? archive.read(ncx.path), let map = XMLTree.parse(bytes).first("navMap")
    {
      toc = parseNCX(map, base: ncx.path)
    }
    if toc.isEmpty {
      toc = spine.enumerated().map {
        TOCEntry(
          id: "spine-\($0.offset)-\($0.element.path)", title: "Chapter \($0.offset + 1)",
          path: $0.element.path, fragment: nil)
      }
    }
    let keySource = identifier.isEmpty ? data : Data(identifier.utf8)
    let key = SHA256.hash(data: keySource).map { String(format: "%02x", $0) }.joined()
    let coverID = metadata?.all("meta").first(where: { $0.attributes["name"] == "cover" })?
      .attributes["content"]
    return Book(
      key: key, title: metadata?.first("title")?.text ?? "Untitled",
      author: metadata?.all("creator").map(\.text).joined(separator: ", ") ?? "",
      language: metadata?.first("language")?.text ?? "en", identifier: identifier,
      cover: manifest.values.first(where: { $0.properties.contains("cover-image") })?.path
        ?? manifest[coverID ?? ""]?.path, manifest: manifest, spine: spine, toc: toc,
      archive: archive)
  }
  private static var protectedError: BookError {
    BookError(message: "This book is protected and can't be opened.")
  }
  private static func target(_ href: String, base: String) -> (String, String?)? {
    guard let path = try? BookPath.resolve(href, relativeTo: base) else { return nil }
    return (path, href.components(separatedBy: "#").dropFirst().first?.removingPercentEncoding)
  }
  private static func parseNav(_ list: XMLNode, base: String, prefix: String = "nav")
    -> [TOCEntry]
  {
    list.children.filter { $0.localName == "li" }.enumerated().compactMap { index, li in
      let a = li.children.first(where: { $0.localName == "a" || $0.localName == "span" })
      let idPrefix = "\(prefix)-\(index)"
      let children =
        li.children.first(where: { $0.localName == "ol" }).map {
          parseNav($0, base: base, prefix: idPrefix)
        } ?? []
      let destination: (String, String?)?
      if let href = a?.attributes["href"] {
        destination = target(href, base: base)
      } else if let first = children.first {
        destination = (first.path, first.fragment)
      } else {
        destination = nil
      }
      guard let (path, fragment) = destination else { return nil }
      return TOCEntry(
        id: "\(idPrefix)-\(path)#\(fragment ?? "")", title: a?.text ?? "Contents",
        path: path, fragment: fragment, children: children)
    }
  }
  private static func parseNCX(_ node: XMLNode, base: String, prefix: String = "ncx")
    -> [TOCEntry]
  {
    node.children.filter { $0.localName == "navPoint" }.enumerated().compactMap { index, point in
      guard let href = point.first("content")?.attributes["src"],
        let (path, fragment) = target(href, base: base)
      else { return nil }
      let idPrefix = "\(prefix)-\(index)"
      return TOCEntry(
        id: "\(idPrefix)-\(point.attributes["id"] ?? href)",
        title: point.first("navLabel")?.text ?? "Chapter", path: path, fragment: fragment,
        children: parseNCX(point, base: base, prefix: idPrefix))
    }
  }
}
