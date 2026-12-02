import Foundation

struct Locator: Codable, Hashable, Sendable {
  var spineIndex: Int
  var progression: Double
  var resourcePath: String?
  init(spineIndex: Int = 0, progression: Double = 0, resourcePath: String? = nil) {
    self.resourcePath = resourcePath.flatMap { try? BookPath.validate($0) }
    self.spineIndex = max(0, spineIndex)
    self.progression = progression.isFinite ? min(1, max(0, progression)) : 0
  }
  func clamped(chapters: Int) -> Locator {
    Locator(
      spineIndex: min(spineIndex, max(0, chapters - 1)), progression: progression,
      resourcePath: resourcePath)
  }
  static func page(progression: Double, count: Int) -> Int {
    min(max(0, count - 1), max(0, Int((progression * Double(max(1, count))).rounded(.down))))
  }
}

struct NavigationHistory {
  private(set) var back: [Locator] = []
  private(set) var forward: [Locator] = []
  mutating func push(_ location: Locator) {
    if back.last != location { back.append(location) }
    forward.removeAll()
  }
  mutating func goBack(from location: Locator) -> Locator? {
    guard let target = back.popLast() else { return nil }
    forward.append(location)
    return target
  }
  mutating func goForward(from location: Locator) -> Locator? {
    guard let target = forward.popLast() else { return nil }
    back.append(location)
    return target
  }
}
