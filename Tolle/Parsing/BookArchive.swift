import CryptoKit
import Foundation
import ZIPFoundation

struct BookError: LocalizedError, Sendable {
  let message: String
  var errorDescription: String? { message }
}

enum BookPath {
  static func resolve(_ reference: String, relativeTo base: String = "") throws -> String {
    let path = reference.components(separatedBy: "#")[0].components(separatedBy: "?")[0]
    guard let decoded = path.removingPercentEncoding, !decoded.hasPrefix("/"),
      !decoded.contains("\\"), !decoded.contains(":"), !decoded.contains("\0")
    else { throw BookError(message: "Unsafe book resource path.") }
    if decoded.isEmpty { return base }
    var parts = base.split(separator: "/").dropLast().map(String.init)
    for part in decoded.split(separator: "/").map(String.init) {
      if part == "." { continue }
      if part == ".." {
        guard !parts.isEmpty else { throw BookError(message: "Resource escapes the book.") }
        parts.removeLast()
      } else {
        parts.append(part)
      }
    }
    return parts.joined(separator: "/")
  }
  static func validate(_ path: String) throws -> String {
    guard !path.hasPrefix("/"), !path.contains("\\"), !path.contains(":"), !path.contains("\0"),
      !path.split(separator: "/").contains(where: { $0 == ".." || $0 == "." })
    else { throw BookError(message: "Unsafe book resource path.") }
    return path
  }
  static func url(_ path: String, fragment: String? = nil) -> URL {
    var c = URLComponents()
    c.scheme = AppIdentity.scheme
    c.host = "book"
    c.path = "/" + path
    c.fragment = fragment
    return c.url!
  }
}

/// ZIPFoundation archives have a shared seek position. Serialize every read, including indexing.
final class BookArchive: @unchecked Sendable {
  private let archive: Archive
  private let lock = NSLock()
  private var obfuscation: [String: String] = [:]
  private var identifier = ""
  init(data: Data) throws { archive = try Archive(data: data, accessMode: .read) }
  func configureFonts(_ fonts: [String: String], identifier: String) {
    lock.lock()
    defer { lock.unlock() }
    obfuscation = fonts
    self.identifier = identifier
  }
  func contains(_ path: String) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    return archive[path] != nil
  }
  func read(_ path: String) throws -> Data {
    let safe = try BookPath.validate(path)
    lock.lock()
    defer { lock.unlock() }
    guard let entry = archive[safe], entry.type == .file, entry.uncompressedSize <= 64 * 1024 * 1024
    else { throw BookError(message: "A book resource is missing or too large: \(safe)") }
    var bytes = Data()
    _ = try archive.extract(entry) { chunk in bytes.append(chunk) }
    if let algorithm = obfuscation[safe] {
      let key: [UInt8]
      let limit: Int
      if algorithm == "http://www.idpf.org/2008/embedding" {
        let clean = identifier.filter { !" \t\r\n".contains($0) }
        key = Array(Insecure.SHA1.hash(data: Data(clean.utf8)))
        limit = 1040
      } else {
        let clean = identifier.replacingOccurrences(of: "urn:uuid:", with: "").replacingOccurrences(
          of: "-", with: "")
        guard clean.count == 32 else { return bytes }
        key = stride(from: 0, to: 32, by: 2).compactMap { i in
          UInt8(String(clean.dropFirst(i).prefix(2)), radix: 16)
        }
        limit = 1024
      }
      guard !key.isEmpty else { return bytes }
      for i in 0..<min(limit, bytes.count) { bytes[i] ^= key[i % key.count] }
    }
    return bytes
  }
}
