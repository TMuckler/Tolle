import AppKit
import SwiftUI

enum ReaderTheme: String, Codable, CaseIterable {
  case system = "Match System"
  case white = "White"
  case sepia = "Sepia"
  case gray = "Gray"
  case night = "Night"
  case slate = "Light Gray"
}
enum ReaderFont: String, Codable, CaseIterable {
  case original = "Original"
  case newYork = "New York"
  case charter = "Charter"
  case georgia = "Georgia"
  case system = "San Francisco"
}
enum PageLayout: String, Codable, CaseIterable {
  case single = "Single Page"
  case spread = "Two Pages"
  case auto = "Auto"
}
struct Palette {
  let background: String
  let text: String
  let secondary: String
  var sidebar: String { background == "#171F28" ? "#1D2631" : background }
  var popover: String { background == "#171F28" ? "#222C38" : background }
  var dark: Bool { ["#5A5A5E", "#1C1C1E", "#171F28"].contains(background) }
}
@MainActor @Observable final class Appearance {
  static let shared = Appearance()
  var theme: ReaderTheme { didSet { save() } }
  var font: ReaderFont { didSet { save() } }
  var size: Double { didSet { save() } }
  var layout: PageLayout { didSet { save() } }
  private init() {
    let d = UserDefaults.standard
    theme = ReaderTheme(rawValue: d.string(forKey: "theme") ?? "") ?? .system
    font = ReaderFont(rawValue: d.string(forKey: "font") ?? "") ?? .charter
    size = d.object(forKey: "size") as? Double ?? 19
    if d.bool(forKey: "portraitReadingDefaultsV1") {
      layout = PageLayout(rawValue: d.string(forKey: "layout") ?? "") ?? .single
    } else {
      layout = .single
      d.set(PageLayout.single.rawValue, forKey: "layout")
      d.set(true, forKey: "portraitReadingDefaultsV1")
    }
  }
  private func save() {
    let d = UserDefaults.standard
    d.set(theme.rawValue, forKey: "theme")
    d.set(font.rawValue, forKey: "font")
    d.set(size, forKey: "size")
    d.set(layout.rawValue, forKey: "layout")
  }
  func changeSize(_ delta: Double) { size = min(36, max(12, size + delta)) }
  func palette(dark: Bool) -> Palette {
    switch theme == .system ? (dark ? .night : .white) : theme {
    case .sepia: Palette(background: "#F8F1E3", text: "#4A3A26", secondary: "#7A6649")
    case .gray: Palette(background: "#5A5A5E", text: "#F2F2F7", secondary: "#D2D2D7")
    case .night: Palette(background: "#1C1C1E", text: "#D8D8DC", secondary: "#9A9AA0")
    case .slate: Palette(background: "#171F28", text: "#DCE7F1", secondary: "#8F9BAB")
    default: Palette(background: "#FFFFFF", text: "#1D1D1F", secondary: "#6E6E73")
    }
  }
  /// Resolve installed faces; CoreText handles script shaping and combining marks.
  var fontStack: String {
    let primary: String
    switch font {
    case .original: primary = ""
    case .newYork: primary = "ui-serif"
    case .charter: primary = "'Charter'"
    case .georgia: primary = "'Georgia'"
    case .system: primary = "-apple-system"
    }
    let fallbacks = ["SBL Greek", "SBL Hebrew", "Times New Roman", "Arial Hebrew", "Raanana"].filter
    { NSFont(name: $0, size: size) != nil }.map { "'\($0)'" }
    return ([primary].filter { !$0.isEmpty } + fallbacks + ["serif"]).joined(separator: ",")
  }
  func configuration(dark: Bool, reduceMotion: Bool) -> [String: Any] {
    let p = palette(dark: dark)
    return [
      "background": p.background, "foreground": p.text, "secondary": p.secondary,
      "font": font == .original ? "" : fontStack, "size": size, "layout": layout.rawValue,
      "reduceMotion": reduceMotion, "highlight": p.dark ? "#785e26" : "#f5dc82",
    ]
  }
}
extension Color {
  init(hex: String) {
    let n = UInt64(hex.dropFirst(), radix: 16) ?? 0
    self.init(
      .sRGB, red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255,
      blue: Double(n & 255) / 255, opacity: 1)
  }
}
extension NSColor {
  convenience init(hex: String) {
    let n = UInt64(hex.dropFirst(), radix: 16) ?? 0
    self.init(
      srgbRed: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255,
      blue: Double(n & 255) / 255, alpha: 1)
  }
}
