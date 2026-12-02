import Foundation

enum AppIdentity {
  static var name: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Reader"
  }
  static let scheme = "tolle-book"
  static let dataDirectory = "com.tmuckler.Tolle"
}
