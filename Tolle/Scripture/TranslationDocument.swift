import Foundation

struct TranslationDocument: Decodable, Sendable {
  struct Verse: Decodable, Sendable {
    let verse: Int
    let text: String
    let headings: [String]?
  }
  struct Chapter: Decodable, Sendable {
    let chapter: Int
    let verses: [Verse]
  }
  struct Book: Decodable, Sendable {
    let id: String
    let name: String
    let chapters: [Chapter]
  }
  let schemaVersion: Int
  let translation: String
  let name: String
  let language: String
  let books: [Book]

  static let maximumBytes = 64 * 1024 * 1024
  static func read(_ url: URL) throws -> (Data, TranslationDocument) {
    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    guard size <= maximumBytes else { throw invalid("File exceeds the 64 MB limit.") }
    let data = try Data(contentsOf: url)
    return (data, try validate(data))
  }
  static func invalid(_ message: String) -> BookError {
    BookError(message: "Cannot import translation: " + message)
  }
  static func validate(_ data: Data) throws -> TranslationDocument {
    guard data.count <= maximumBytes else { throw invalid("File exceeds the 64 MB limit.") }
    let document: TranslationDocument
    do {
      document = try JSONDecoder().decode(Self.self, from: data)
    } catch let error as DecodingError {
      func path(_ keys: [any CodingKey]) -> String {
        keys.reduce("$") { result, key in
          key.intValue.map { result + "[\($0)]" } ?? result + "." + key.stringValue
        }
      }
      switch error {
      case .keyNotFound(let key, let context):
        throw invalid("Missing required field \(path(context.codingPath + [key])).")
      case .typeMismatch(_, let context), .valueNotFound(_, let context):
        throw invalid("Invalid value at \(path(context.codingPath)): \(context.debugDescription)")
      case .dataCorrupted(let context):
        throw invalid("Invalid JSON at \(path(context.codingPath)): \(context.debugDescription)")
      @unknown default: throw invalid("The file is not valid translation JSON.")
      }
    }
    guard document.schemaVersion == 1 else { throw invalid("schemaVersion must be 1.") }
    guard BibleTranslation(rawValue: document.translation) != nil else {
      throw invalid(
        "translation must contain 1 to 24 uppercase ASCII letters, digits, underscores, or hyphens, starting with a letter."
      )
    }
    guard !document.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw invalid("name must not be empty.")
    }
    guard !document.language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw invalid("language must not be empty.")
    }
    let catalogData = try Data(
      contentsOf: ScriptureResources.directory.appendingPathComponent("BibleBooks.json"))
    struct Books: Decodable {
      struct Entry: Decodable { let id: String }
      let books: [Entry]
    }
    let known = Set(try JSONDecoder().decode(Books.self, from: catalogData).books.map(\.id))
    guard !document.books.isEmpty else { throw invalid("books must contain at least one book.") }
    var seen = Set<String>()
    for (bi, book) in document.books.enumerated() {
      let bp = "books[\(bi)]"
      guard known.contains(book.id) else {
        throw invalid("\(bp).id is not a supported book ID: \(book.id).")
      }
      guard seen.insert(book.id).inserted else { throw invalid("\(bp).id duplicates \(book.id).") }
      guard !book.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw invalid("\(bp).name must not be empty.")
      }
      guard !book.chapters.isEmpty else { throw invalid("\(bp).chapters must not be empty.") }
      var previousChapter = 0
      for (ci, chapter) in book.chapters.enumerated() {
        let cp = "\(bp).chapters[\(ci)]"
        guard chapter.chapter > previousChapter, chapter.chapter <= 999 else {
          throw invalid(
            "\(cp).chapter must be a positive integer at most 999, unique and in increasing order.")
        }
        previousChapter = chapter.chapter
        guard !chapter.verses.isEmpty else { throw invalid("\(cp).verses must not be empty.") }
        var previousVerse = 0
        for (vi, verse) in chapter.verses.enumerated() {
          let vp = "\(cp).verses[\(vi)]"
          guard verse.verse > previousVerse, verse.verse <= 999 else {
            throw invalid(
              "\(vp).verse must be a positive integer at most 999, unique and in increasing order.")
          }
          previousVerse = verse.verse
          guard !verse.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw invalid("\(vp).text must not be empty.")
          }
        }
      }
    }
    return document
  }

  var inventory: [String: BibleVerseCatalog.Book] {
    Dictionary(
      uniqueKeysWithValues: books.map { book in
        (
          book.id,
          BibleVerseCatalog.Book(
            name: book.name,
            chapters:
              Dictionary(
                uniqueKeysWithValues: book.chapters.map {
                  (String($0.chapter), $0.verses.map(\.verse))
                }))
        )
      })
  }
}
