import Foundation

struct BibleTranslation: RawRepresentable, Codable, Hashable, Sendable, Identifiable {
  let rawValue: String
  init?(rawValue: String) {
    guard let match = rawValue.range(of: #"^[A-Z][A-Z0-9_-]{0,23}$"#, options: .regularExpression),
      match == rawValue.startIndex..<rawValue.endIndex
    else {
      return nil
    }
    self.rawValue = rawValue
  }
  static let kjv = BibleTranslation(rawValue: "KJV")!
  static let bsb = BibleTranslation(rawValue: "BSB")!
  static let allCases: [BibleTranslation] = [.kjv, .bsb]
  var id: String { rawValue }
}

struct BibleVerseRange: Codable, Equatable, Sendable {
  let chapter: Int
  let startVerse: Int?
  let endChapter: Int?
  let endVerse: Int?
}

struct BibleReference: Codable, Equatable, Sendable {
  let bookID: String
  let ranges: [BibleVerseRange]
  var isChapterOnly: Bool { ranges.count == 1 && ranges[0].startVerse == nil }

  func label(bookName: String) -> String {
    var previousChapter: Int?
    let parts = ranges.map { range in
      let chapter = range.chapter
      guard let first = range.startVerse else { return String(chapter) }
      var part = previousChapter == chapter ? String(first) : "\(chapter):\(first)"
      if let last = range.endVerse, let endChapter = range.endChapter {
        if endChapter != chapter {
          part += "–\(endChapter):\(last)"
        } else if last != first {
          part += "–\(last)"
        }
      }
      let separator = previousChapter == nil ? "" : previousChapter == chapter ? ", " : "; "
      previousChapter = range.endChapter ?? chapter
      return separator + part
    }
    return bookName + " " + parts.joined()
  }
}

struct BibleVerseAddress: Hashable, Sendable {
  let chapter: Int
  let verse: Int
}

struct BibleVerseCatalog: Codable, Sendable {
  struct Book: Codable, Sendable {
    let name: String
    let chapters: [String: [Int]]
  }
  let books: [String: Book]
  let missing: [String: [String: [String: [Int]]]]
  func available(_ translation: BibleTranslation, bookID: String, address: BibleVerseAddress)
    -> Bool
  {
    guard books[bookID]?.chapters[String(address.chapter)]?.contains(address.verse) == true else {
      return false
    }
    guard missing[translation.rawValue] != nil else { return false }
    return missing[translation.rawValue]?[bookID]?[String(address.chapter)]?.contains(address.verse)
      != true
  }

  /// Validate both ends and enumerate actual union verse numbers, never guessed chapter lengths.
  func addresses(for reference: BibleReference) -> [BibleVerseAddress]? {
    guard let book = books[reference.bookID], !reference.ranges.isEmpty,
      reference.ranges.count <= 256
    else { return nil }
    var result: [BibleVerseAddress] = []
    for range in reference.ranges {
      guard let firstChapter = book.chapters[String(range.chapter)] else { return nil }
      guard let firstVerse = range.startVerse else {
        guard reference.isChapterOnly else { return nil }
        return firstChapter.map { BibleVerseAddress(chapter: range.chapter, verse: $0) }
      }
      let endChapter = range.endChapter ?? range.chapter
      let endVerse = range.endVerse ?? firstVerse
      guard range.chapter <= endChapter, endChapter - range.chapter <= 150,
        firstChapter.contains(firstVerse),
        book.chapters[String(endChapter)]?.contains(endVerse) == true,
        range.chapter != endChapter || firstVerse <= endVerse
      else { return nil }
      for chapter in range.chapter...endChapter {
        guard let numbers = book.chapters[String(chapter)] else { return nil }
        result += numbers.filter {
          (chapter != range.chapter || $0 >= firstVerse)
            && (chapter != endChapter || $0 <= endVerse)
        }.map { BibleVerseAddress(chapter: chapter, verse: $0) }
      }
    }
    var seen = Set<BibleVerseAddress>()
    return result.filter { seen.insert($0).inserted }
  }
}
