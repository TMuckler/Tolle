import Foundation

struct SearchHit: Identifiable, Sendable {
  let spineIndex: Int
  let offset: Int
  let progression: Double
  let context: String
  var id: String { "\(spineIndex):\(offset)" }
}
struct FoldedText: Sendable {
  let original: String
  let text: String
  let offsets: [Int]
  init(_ original: String) {
    self.original = original
    var text = ""
    var offsets: [Int] = []
    var position = 0
    for scalar in original.unicodeScalars {
      let folded = String(scalar).decomposedStringWithCanonicalMapping.unicodeScalars.filter {
        ![.nonspacingMark, .spacingMark, .enclosingMark].contains($0.properties.generalCategory)
      }.map(String.init).joined().folding(
        options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX")
      ).replacingOccurrences(of: "ß", with: "ss").replacingOccurrences(of: "ς", with: "σ")
      text += folded
      offsets.append(contentsOf: repeatElement(position, count: folded.utf16.count))
      position += scalar.utf16.count
    }
    self.text = text
    self.offsets = offsets
  }
  func matches(_ query: String, spine: Int) -> [SearchHit] {
    let needle = FoldedText(query).text
    guard !needle.isEmpty else { return [] }
    let haystack = text as NSString
    let source = original as NSString
    var hits: [SearchHit] = []
    var start = 0
    while start < haystack.length {
      let range = haystack.range(
        of: needle, options: [], range: NSRange(location: start, length: haystack.length - start))
      if range.location == NSNotFound { break }
      let offset = offsets[range.location]
      let left = max(0, offset - 55)
      let right = min(source.length, offset + needle.utf16.count + 90)
      let context = source.substring(with: NSRange(location: left, length: right - left))
        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
      hits.append(
        SearchHit(
          spineIndex: spine, offset: offset,
          progression: Double(offset) / Double(max(1, source.length)), context: context))
      start = range.location + max(1, range.length)
    }
    return hits
  }
}
actor BookSearch {
  private var chapters: [FoldedText] = []
  private var built = false
  func build(_ book: Book) {
    guard !built else { return }
    chapters = book.spine.map { item in
      guard let data = try? book.archive.read(item.path),
        var html = String(data: data, encoding: .utf8)
      else { return FoldedText("") }
      html = html.replacingOccurrences(
        of: "<(script|style)\\b[^>]*>[\\s\\S]*?</\\1>", with: "",
        options: [.regularExpression, .caseInsensitive]
      ).replacingOccurrences(of: "&nbsp;", with: "&#160;")
      let root = XMLTree.parse(Data(html.utf8), tolerantHTML: true)
      let text = root.first("body")?.value ?? root.value
      return FoldedText(text)
    }
    built = true
  }
  func search(_ query: String) -> [SearchHit] {
    chapters.enumerated().flatMap { $0.element.matches(query, spine: $0.offset) }
  }
}
