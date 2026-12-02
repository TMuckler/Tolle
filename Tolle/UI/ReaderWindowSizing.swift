import AppKit

@MainActor enum ReaderWindowSizing {
  static let defaultWidth: CGFloat = 740
  static let defaultHeight: CGFloat = 1040

  static func portraitFrame(in visibleFrame: NSRect, around current: NSRect) -> NSRect {
    let available = visibleFrame.insetBy(dx: 16, dy: 16)
    let height = min(defaultHeight, available.height)
    let width = min(defaultWidth, max(500, height * 0.72), available.width)
    let x = min(max(current.midX - width / 2, available.minX), available.maxX - width)
    let y = min(max(current.midY - height / 2, available.minY), available.maxY - height)
    return NSRect(x: x, y: y, width: width, height: height)
  }

  static func configure(_ window: NSWindow, bookKey: String, defaults: UserDefaults = .standard) {
    let migrationKey = "portraitWindowV1." + bookKey
    if defaults.bool(forKey: migrationKey), window.setFrameUsingName(bookKey) {
      window.setFrameAutosaveName(bookKey)
      return
    }
    window.setFrameAutosaveName(bookKey)
    guard let screen = window.screen ?? NSScreen.main else { return }
    window.setFrame(portraitFrame(in: screen.visibleFrame, around: window.frame), display: true)
    window.saveFrame(usingName: bookKey)
    defaults.set(true, forKey: migrationKey)
  }
}
