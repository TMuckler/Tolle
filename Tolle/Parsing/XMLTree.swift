import Foundation

final class XMLNode {
  let name: String
  let attributes: [String: String]
  var children: [XMLNode] = []
  var value = ""
  weak var parent: XMLNode?
  init(_ name: String, _ attributes: [String: String] = [:]) {
    self.name = name
    self.attributes = attributes
  }
  var localName: String { name.components(separatedBy: ":").last ?? name }
  var text: String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
  func all(_ local: String) -> [XMLNode] {
    children.flatMap { ($0.localName == local ? [$0] : []) + $0.all(local) }
  }
  func first(_ local: String) -> XMLNode? { all(local).first }
  func attribute(_ local: String) -> String? {
    attributes.first { $0.key.components(separatedBy: ":").last == local }?.value
  }
}

final class XMLTree: NSObject, XMLParserDelegate {
  let root = XMLNode("root")
  private var stack: [XMLNode] = []
  private var nodeCount = 0
  private var aborted = false
  static func parse(_ data: Data, tolerantHTML: Bool = false) -> XMLNode {
    let tree = XMLTree()
    tree.stack = [tree.root]
    let parser = XMLParser(data: data)
    parser.shouldResolveExternalEntities = false
    parser.delegate = tree
    let valid = parser.parse()
    if !valid, !tree.aborted, tolerantHTML,
      let document = try? XMLDocument(
        data: data, options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever]),
      let element = document.rootElement()
    {
      var convertedCount = 0
      func convert(_ element: XMLElement, depth: Int) -> XMLNode? {
        convertedCount += 1
        guard depth < 128, convertedCount < 500_000 else { return nil }
        let attributes = Dictionary(
          (element.attributes ?? []).compactMap { attribute -> (String, String)? in
            guard let name = attribute.name, let value = attribute.stringValue else { return nil }
            return (name, value)
          }, uniquingKeysWith: { first, _ in first })
        let node = XMLNode(element.name ?? "", attributes)
        node.value = element.stringValue ?? ""
        node.children = (element.children ?? []).compactMap { $0 as? XMLElement }.compactMap {
          child in
          guard let value = convert(child, depth: depth + 1) else { return nil }
          value.parent = node
          return value
        }
        return node
      }
      if let converted = convert(element, depth: 0) { tree.root.children = [converted] }
    }
    return tree.root
  }
  func parser(
    _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
    qualifiedName: String?, attributes: [String: String]
  ) {
    nodeCount += 1
    guard stack.count < 128, nodeCount < 500_000 else {
      aborted = true
      parser.abortParsing()
      return
    }
    let node = XMLNode(name, attributes)
    node.parent = stack.last
    stack.last?.children.append(node)
    stack.append(node)
  }
  func parser(_ parser: XMLParser, foundCharacters string: String) {
    for node in stack { node.value += string }
  }
  func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
    if let s = String(data: CDATABlock, encoding: .utf8) { for n in stack { n.value += s } }
  }
  func parser(
    _ parser: XMLParser, didEndElement: String, namespaceURI: String?, qualifiedName: String?
  ) { if stack.count > 1 { stack.removeLast() } }
}
