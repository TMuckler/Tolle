import Foundation
import Observation

extension Notification.Name {
  static let translationsChanged = Notification.Name("translationsChanged")
}

@MainActor @Observable final class TranslationLibrary {
  static let shared = TranslationLibrary()
  nonisolated static var defaultDirectory: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(AppIdentity.dataDirectory).appendingPathComponent(
        "Translations", isDirectory: true)
  }
  private(set) var available: [BibleTranslation] = BibleTranslation.allCases
  private(set) var names: [BibleTranslation: String] = [
    .kjv: "King James Version", .bsb: "Berean Standard Bible",
  ]
  private(set) var catalog: BibleVerseCatalog?
  private(set) var loading = false
  var error: String?
  let directory: URL
  private var importing = Set<BibleTranslation>()
  private var inventories: [BibleTranslation: [String: BibleVerseCatalog.Book]] = [:]
  private let bundled: BibleVerseCatalog

  init(directory: URL = defaultDirectory) {
    self.directory = directory
    bundled = (try? ScriptureResources.catalog()) ?? BibleVerseCatalog(books: [:], missing: [:])
    catalog = bundled
  }

  func loadImports() async {
    guard !loading else { return }
    loading = true
    defer { loading = false }
    let directory = directory
    let loaded = await Task.detached {
      var results: [(TranslationDocument, URL)] = []
      var errors: [String] = []
      if FileManager.default.fileExists(atPath: directory.path) {
        do {
          for url in try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
          )
          .filter({ $0.pathExtension.lowercased() == "json" }).sorted(by: {
            $0.lastPathComponent < $1.lastPathComponent
          }) {
            do {
              let (_, document) = try TranslationDocument.read(url)
              guard url.lastPathComponent == document.translation + ".json",
                !BibleTranslation.allCases.contains(
                  BibleTranslation(rawValue: document.translation)!)
              else {
                throw TranslationDocument.invalid(
                  "The saved filename or identifier conflicts with a bundled translation.")
              }
              results.append((document, url))
            } catch { errors.append(url.lastPathComponent + ": " + error.localizedDescription) }
          }
        } catch { errors.append(error.localizedDescription) }
      }
      return (results, errors)
    }.value
    for (document, _) in loaded.0 { register(document) }
    if !loaded.1.isEmpty { error = loaded.1.joined(separator: "\n") }
    publish()
  }

  @discardableResult func importFile(_ url: URL) async throws -> BibleTranslation {
    let accessing = url.startAccessingSecurityScopedResource()
    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
    let (data, document) = try await Task.detached { try TranslationDocument.read(url) }.value
    let id = BibleTranslation(rawValue: document.translation)!
    guard !available.contains(id), !importing.contains(id) else {
      throw TranslationDocument.invalid(
        "\(id.rawValue) is already installed. Choose a different translation identifier.")
    }
    importing.insert(id)
    defer { importing.remove(id) }
    let destination = directory.appendingPathComponent(id.rawValue + ".json")
    guard !FileManager.default.fileExists(atPath: destination.path) else {
      throw TranslationDocument.invalid(
        "A saved file for \(id.rawValue) already exists; it has not been overwritten.")
    }
    let directory = directory
    try await Task.detached {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try data.write(to: destination, options: .atomic)
    }.value
    register(document)
    publish()
    return id
  }
  private func register(_ document: TranslationDocument) {
    let id = BibleTranslation(rawValue: document.translation)!
    if !available.contains(id) { available.append(id) }
    names[id] = document.name
    inventories[id] = document.inventory
  }
  private func publish() {
    var books = bundled.books
    for inventory in inventories.values {
      for (id, entry) in inventory {
        var chapters = books[id]?.chapters ?? [:]
        for (chapter, numbers) in entry.chapters {
          chapters[chapter] = Array(Set(chapters[chapter] ?? []).union(numbers)).sorted()
        }
        books[id] = BibleVerseCatalog.Book(
          name: bundled.books[id]?.name ?? entry.name, chapters: chapters)
      }
    }
    var missing: [String: [String: [String: [Int]]]] = [:]
    for translation in available {
      var absent: [String: [String: [Int]]] = [:]
      for (bookID, book) in books {
        for (chapter, numbers) in book.chapters {
          let present: Set<Int>
          if let imported = inventories[translation] {
            present = Set(imported[bookID]?.chapters[chapter] ?? [])
          } else {
            present = Set(
              (bundled.books[bookID]?.chapters[chapter] ?? []).filter {
                bundled.available(
                  translation, bookID: bookID,
                  address: BibleVerseAddress(chapter: Int(chapter)!, verse: $0))
              })
          }
          let omitted = numbers.filter { !present.contains($0) }
          if !omitted.isEmpty { absent[bookID, default: [:]][chapter] = omitted }
        }
      }
      missing[translation.rawValue] = absent
    }
    catalog = BibleVerseCatalog(books: books, missing: missing)
    NotificationCenter.default.post(name: .translationsChanged, object: self)
  }
}
