import Foundation

struct Footnote: Identifiable {
  let id = UUID()
  let text: String
  let path: String
  let fragment: String
  let attributedText: AttributedString?
  init(text: String, path: String, fragment: String, attributedText: AttributedString? = nil) {
    self.text = text
    self.path = path
    self.fragment = fragment
    self.attributedText = attributedText
  }
}
private final class NoteDocumentCache: @unchecked Sendable {
  static let shared = NoteDocumentCache()
  private let lock = NSLock()
  private var entries: [(key: String, tree: XMLNode, xml: XMLDocument?)] = []
  func load(book: Book, path: String) -> (tree: XMLNode, xml: XMLDocument?)? {
    let key = book.key + "|" + path
    lock.lock()
    if let hit = entries.first(where: { $0.key == key }) {
      lock.unlock()
      return (hit.tree, hit.xml)
    }
    lock.unlock()
    guard let bytes = try? book.archive.read(path),
      let html = String(data: bytes, encoding: .utf8) ?? String(data: bytes, encoding: .isoLatin1)
    else { return nil }
    let normalized = Data(html.replacingOccurrences(of: "&nbsp;", with: "&#160;").utf8)
    let tree = XMLTree.parse(normalized, tolerantHTML: true)
    let xml =
      (try? XMLDocument(data: normalized, options: [.nodeLoadExternalEntitiesNever]))
      ?? (try? XMLDocument(
        data: normalized, options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever]))
    lock.lock()
    if !entries.contains(where: { $0.key == key }) {
      if entries.count >= 8 { entries.removeFirst() }
      entries.append((key: key, tree: tree, xml: xml))
    }
    lock.unlock()
    return (tree, xml)
  }
}
enum FootnoteDetector {
  static func isShortMarker(_ label: String) -> Bool {
    let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.count <= 8 else { return false }
    return trimmed.range(
      of: #"^(?:\[?\d{1,4}[a-zA-Z]?\]?|\(\d{1,4}\)|[*†‡§#]+|\[?[a-zA-Z]\]?|\([a-zA-Z]\)|(?:fn|n)\.?\s*\d{1,4})$"#,
      options: .regularExpression) != nil
  }
  static func isNote(
    linkType: String, targetType: String, superscript: Bool, label: String, path: String,
    targetClass: String = ""
  ) -> Bool {
    let links = Set(linkType.split(whereSeparator: \.isWhitespace).map { $0.lowercased() })
    let targets = Set(targetType.split(whereSeparator: \.isWhitespace).map { $0.lowercased() })
    if !links.isDisjoint(with: ["noteref", "doc-noteref"])
      || !targets.isDisjoint(with: [
        "footnote", "endnote", "rearnote", "doc-footnote", "doc-endnote",
      ])
    {
      return true
    }
    let marker = superscript || isShortMarker(label)
    guard marker, label.trimmingCharacters(in: .whitespacesAndNewlines).count <= 8 else {
      return false
    }
    let lowerClass = targetClass.lowercased()
    let classTokens = Set(
      lowerClass.split { !$0.isLetter && !$0.isNumber && $0 != "_" && $0 != "-" }.map(String.init))
    if !classTokens.isDisjoint(with: [
      "footnote", "footnotes", "endnote", "endnotes", "rearnote", "rearnotes", "tfoot",
      "_idfootnote", "refnote", "note", "notes", "notes-numbered", "fn", "enote",
    ]) || lowerClass.contains("footnote") || lowerClass.contains("endnote") {
      return true
    }
    return superscript && path.lowercased().contains("note")
  }
  private static func normalizedMarker(_ s: String) -> String {
    s.trimmingCharacters(in: CharacterSet(charactersIn: "[](). \t\r\n"))
  }
  static func extract(
    book: Book, path: String, fragment: String, linkType: String, superscript: Bool, label: String,
    sourcePath: String? = nil, sourceFragment: String? = nil
  ) -> Footnote? {
    guard let cached = NoteDocumentCache.shared.load(book: book, path: path) else { return nil }
    let tree = cached.tree
    func find(_ n: XMLNode) -> XMLNode? {
      if n.attributes["id"] == fragment || n.attributes["name"] == fragment { return n }
      for child in n.children { if let found = find(child) { return found } }
      return nil
    }
    guard var node = find(tree) else { return nil }
    var typeParts: [String] = []
    var classParts: [String] = []
    var current: XMLNode? = node
    while let item = current, item.localName != "body" {
      typeParts.append(item.attribute("type") ?? "")
      typeParts.append(item.attributes["role"] ?? "")
      classParts.append(item.attributes["class"] ?? "")
      current = item.parent
    }
    let type = typeParts.joined(separator: " ")
    let targetClass = classParts.joined(separator: " ")
    // Older converted EPUBs identify a note only by its reciprocal backlink.
    let blockNames = ["p", "div", "li", "aside", "section"]
    var block = node
    while !blockNames.contains(block.localName), let parent = block.parent,
      parent.localName != "body"
    { block = parent }
    let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
    let reciprocal =
      (superscript || isShortMarker(label)) && trimmedLabel.count <= 8
      && sourcePath != nil && sourceFragment?.isEmpty == false
      && ([block] + block.all("a")).contains { candidate in
        guard let href = candidate.attributes["href"],
          let resolved = try? BookPath.resolve(href, relativeTo: path)
        else { return false }
        return resolved == sourcePath
          && href.components(separatedBy: "#").dropFirst().joined(separator: "#")
            .removingPercentEncoding == sourceFragment
      }
    let cleanMarker = normalizedMarker(trimmedLabel)
    let leadingMarkerMatch: Bool = {
      guard superscript, isShortMarker(label), !cleanMarker.isEmpty,
        !["h1", "h2", "h3", "h4", "h5", "h6"].contains(block.localName)
      else { return false }
      let lead = (block.all("sup").first?.text ?? block.all("a").first?.text ?? "")
      return !lead.isEmpty && normalizedMarker(lead) == cleanMarker
    }()
    guard
      reciprocal || leadingMarkerMatch
        || isNote(
          linkType: linkType, targetType: type, superscript: superscript, label: label, path: path,
          targetClass: targetClass)
    else { return nil }
    // Some books put the ID on a leading anchor instead of the paragraph.
    if reciprocal || leadingMarkerMatch || node.text.isEmpty || node.localName == "a" {
      node = block
    }
    var ancestor = node.parent
    while let parent = ancestor, parent.localName != "body" {
      let tokens = ((parent.attribute("type") ?? "") + " " + (parent.attributes["role"] ?? ""))
        .split(separator: " ")
      if tokens.contains(where: {
        ["footnote", "endnote", "rearnote", "doc-footnote", "doc-endnote"].contains(String($0))
      }) {
        node = parent
        break
      }
      ancestor = parent.parent
    }
    let containerBlocks = Set(["p", "div", "ol", "ul"])
    func extractText(_ element: XMLNode) -> String {
      if ["ol", "ul"].contains(element.localName) {
        let items = element.children.filter { $0.localName == "li" }.map(extractText).filter {
          !$0.isEmpty
        }
        return items.isEmpty ? element.text : items.joined(separator: "\n")
      }
      let blocks = element.children.filter { containerBlocks.contains($0.localName) }
      if blocks.isEmpty { return element.text }
      let childChars = element.children.reduce(0) {
        $0 + $1.text.filter { !$0.isWhitespace }.count
      }
      let totalChars = element.text.filter { !$0.isWhitespace }.count
      if totalChars > childChars { return element.text }
      return blocks.map(extractText).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
    let content = extractText(node)
    let text = content.replacingOccurrences(of: "↩", with: "").replacingOccurrences(
      of: "↵", with: ""
    ).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }
    let attributed = buildAttributed(
      xml: cached.xml, fragment: fragment, targetTag: node.localName,
      targetID: node.attributes["id"])
    return Footnote(text: text, path: path, fragment: fragment, attributedText: attributed)
  }

  private static func buildAttributed(
    xml: XMLDocument?, fragment: String, targetTag: String, targetID: String?
  ) -> AttributedString? {
    guard let root = xml?.rootElement() else { return nil }
    func findElement(_ el: XMLElement, id: String) -> XMLElement? {
      if el.attribute(forName: "id")?.stringValue == id
        || el.attribute(forName: "name")?.stringValue == id
      {
        return el
      }
      for child in el.children ?? [] {
        if let childEl = child as? XMLElement, let found = findElement(childEl, id: id) {
          return found
        }
      }
      return nil
    }
    guard var target = findElement(root, id: targetID ?? fragment) ?? findElement(root, id: fragment)
    else { return nil }
    let blockNames = Set(["p", "div", "li", "aside", "section"])
    while !blockNames.contains((target.localName ?? target.name ?? "").lowercased()),
      let parent = target.parent as? XMLElement,
      (parent.localName ?? parent.name ?? "").lowercased() != "body"
    { target = parent }
    if let targetID, (target.localName ?? target.name ?? "").lowercased() != targetTag,
      let matched = findElement(root, id: targetID)
    {
      target = matched
    }

    func renderInline(_ node: Foundation.XMLNode, italic: Bool, bold: Bool) -> AttributedString {
      if node.kind == .text {
        let raw = (node.stringValue ?? "")
          .replacingOccurrences(of: "↩", with: "")
          .replacingOccurrences(of: "↵", with: "")
          .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        var attr = AttributedString(raw)
        if italic && bold {
          attr.inlinePresentationIntent = [.emphasized, .stronglyEmphasized]
        } else if italic {
          attr.inlinePresentationIntent = .emphasized
        } else if bold {
          attr.inlinePresentationIntent = .stronglyEmphasized
        }
        return attr
      }
      guard let el = node as? XMLElement else { return AttributedString() }
      let tag = (el.localName ?? el.name ?? "").lowercased()
      if tag == "br" { return AttributedString("\n") }
      if tag == "script" || tag == "style" { return AttributedString() }
      let cls = (el.attribute(forName: "class")?.stringValue ?? "").lowercased()
      let nextItalic = italic || tag == "em" || tag == "i" || tag == "cite" || cls.contains("italic")
      let nextBold = bold || tag == "strong" || tag == "b" || cls.contains("bold")
      var result = AttributedString()
      for child in el.children ?? [] {
        result += renderInline(child, italic: nextItalic, bold: nextBold)
      }
      return result
    }

    func renderBlock(_ el: XMLElement) -> AttributedString {
      let tag = (el.localName ?? el.name ?? "").lowercased()
      if tag == "ol" || tag == "ul" {
        let items = (el.children ?? []).compactMap { $0 as? XMLElement }.filter {
          ($0.localName ?? $0.name ?? "").lowercased() == "li"
        }.map(renderBlock).filter { !$0.characters.isEmpty }
        var joined = AttributedString()
        for (i, item) in items.enumerated() {
          if i > 0 { joined += AttributedString("\n") }
          joined += item
        }
        return joined
      }
      let blockTags = Set(["p", "div", "ol", "ul", "blockquote"])
      let childBlocks = (el.children ?? []).compactMap { $0 as? XMLElement }.filter {
        blockTags.contains(($0.localName ?? $0.name ?? "").lowercased())
      }
      if childBlocks.isEmpty {
        var out = AttributedString()
        for child in el.children ?? [] {
          out += renderInline(child, italic: false, bold: false)
        }
        let plain = String(out.characters)
        if plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          return AttributedString()
        }
        // Trim leading/trailing whitespace on the block without stripping styling inside.
        var trimmed = out
        while let first = trimmed.characters.first, first.isWhitespace {
          trimmed.removeSubrange(trimmed.startIndex..<trimmed.index(afterCharacter: trimmed.startIndex))
        }
        while let last = trimmed.characters.last, last.isWhitespace {
          let before = trimmed.index(beforeCharacter: trimmed.endIndex)
          trimmed.removeSubrange(before..<trimmed.endIndex)
        }
        return trimmed
      }
      var result = AttributedString()
      var hasContent = false
      for child in el.children ?? [] {
        if let childEl = child as? XMLElement,
          blockTags.contains((childEl.localName ?? childEl.name ?? "").lowercased())
        {
          let part = renderBlock(childEl)
          if !part.characters.isEmpty {
            if hasContent { result += AttributedString("\n\n") }
            result += part
            hasContent = true
          }
        } else {
          let inline = renderInline(child, italic: false, bold: false)
          if !String(inline.characters).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if hasContent { result += AttributedString("\n\n") }
            result += inline
            hasContent = true
          }
        }
      }
      return result
    }

    let rendered = renderBlock(target)
    return rendered.characters.isEmpty ? nil : rendered
  }
}
