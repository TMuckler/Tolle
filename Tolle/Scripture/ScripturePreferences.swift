import Foundation
import Observation

@MainActor @Observable final class ScripturePreferences {
  static let shared = ScripturePreferences()
  var linkReferences: Bool {
    didSet { defaults.set(linkReferences, forKey: "linkScriptureReferences") }
  }
  var defaultTranslation: BibleTranslation {
    didSet { defaults.set(defaultTranslation.rawValue, forKey: "defaultBibleTranslation") }
  }
  private let defaults: UserDefaults
  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    linkReferences = defaults.object(forKey: "linkScriptureReferences") as? Bool ?? true
    defaultTranslation =
      BibleTranslation(rawValue: defaults.string(forKey: "defaultBibleTranslation") ?? "") ?? .kjv
  }
}
