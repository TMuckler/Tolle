import SwiftUI
import UniformTypeIdentifiers

extension UTType {
  static let epub = UTType(importedAs: "org.idpf.epub-container")
}

struct EPUBDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.epub] }
  static var writableContentTypes: [UTType] { [] }
  let data: Data
  init(configuration: ReadConfiguration) throws {
    guard let data = configuration.file.regularFileContents else {
      throw CocoaError(.fileReadCorruptFile)
    }
    self.data = data
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    throw CocoaError(.fileWriteNoPermission)
  }
}
