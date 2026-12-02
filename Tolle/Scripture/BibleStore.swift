import Foundation

struct ScriptureVerse: Identifiable, Sendable {
  let address: BibleVerseAddress
  let text: String?
  var id: String { "\(address.chapter):\(address.verse)" }
}

actor BibleStore {
  static let shared = BibleStore()
  private let resourceDirectory: URL
  private let importedDirectory: URL
  private var translations: [BibleTranslation: [String: [Int: [Int: String]]]] = [:]

  init(
    resourceDirectory: URL = ScriptureResources.directory,
    importedDirectory: URL = TranslationLibrary.defaultDirectory
  ) {
    self.importedDirectory = importedDirectory
    self.resourceDirectory = resourceDirectory
  }
  func passage(
    _ reference: BibleReference, translation: BibleTranslation, catalog: BibleVerseCatalog
  ) throws -> [ScriptureVerse] {
    guard let addresses = catalog.addresses(for: reference) else {
      throw BookError(message: "This Scripture reference could not be found.")
    }
    if translations[translation] == nil {
      let url =
        BibleTranslation.allCases.contains(translation)
        ? resourceDirectory.appendingPathComponent("Bibles/\(translation.rawValue).json")
        : importedDirectory.appendingPathComponent("\(translation.rawValue).json")
      let (_, bible) = try TranslationDocument.read(url)
      guard bible.translation == translation.rawValue else {
        throw BookError(message: "The Bible translation file has the wrong identifier.")
      }
      var books: [String: [Int: [Int: String]]] = [:]
      for book in bible.books {
        var chapters: [Int: [Int: String]] = [:]
        for chapter in book.chapters {
          chapters[chapter.chapter] = Dictionary(
            chapter.verses.map { ($0.verse, $0.text) }, uniquingKeysWith: { first, _ in first })
        }
        books[book.id] = chapters
      }
      translations[translation] = books
    }
    return addresses.map { address in
      ScriptureVerse(
        address: address,
        text: translations[translation]?[reference.bookID]?[address.chapter]?[address.verse])
    }
  }
  func loadedTranslations() -> Set<BibleTranslation> { Set(translations.keys) }
}

enum ScriptureResources {
  static var directory: URL { Bundle.main.resourceURL!.appendingPathComponent("Resources") }
  static func catalog(in directory: URL = directory) throws -> BibleVerseCatalog {
    try JSONDecoder().decode(
      BibleVerseCatalog.self,
      from: Data(contentsOf: directory.appendingPathComponent("BibleVerseIndex.json")))
  }
}
