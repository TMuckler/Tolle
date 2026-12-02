import XCTest

@testable import Tolle

final class LocatorTests: XCTestCase {
  func testClamps() {
    XCTAssertEqual(Locator(spineIndex: -2, progression: 2), Locator(spineIndex: 0, progression: 1))
    XCTAssertEqual(Locator(progression: .nan).progression, 0)
  }
  func testPageMathAndHistory() {
    XCTAssertEqual(Locator.page(progression: 1, count: 10), 9)
    var h = NavigationHistory()
    let a = Locator(progression: 0.2)
    let b = Locator(progression: 0.8)
    h.push(a)
    XCTAssertEqual(h.goBack(from: b), a)
    XCTAssertEqual(h.goForward(from: a), b)
    h.push(a)
    XCTAssertTrue(h.forward.isEmpty)
  }
  @MainActor func testJSONRoundTrip() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = StateStore(directory: dir)
    let locator = Locator(spineIndex: 3, progression: 0.431)
    store.updatePosition(locator, key: "test", date: Date())
    XCTAssertEqual(StateStore(directory: dir).state("test").position?.locator, locator)
  }
}
