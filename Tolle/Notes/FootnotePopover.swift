import AppKit
import SwiftUI

@MainActor final class FootnotePresenter {
  private(set) var currentNote: Footnote?
  private var popover: NSPopover?
  func show(_ note: Footnote, rect: NSRect, session: ReaderSession) {
    guard let web = session.webView else { return }
    popover?.close()
    currentNote = note
    let popover = NSPopover()
    popover.behavior = .transient
    popover.animates = !session.reduceMotion
    popover.contentViewController = NSHostingController(
      rootView: FootnoteContent(
        note: note, session: session, dismiss: { [weak popover] in popover?.close() }))
    popover.contentSize = NSSize(width: 420, height: 300)
    // DOM client coordinates have a top-left origin, as does the flipped web view.
    popover.show(relativeTo: rect, of: web, preferredEdge: .maxY)
    self.popover = popover
  }
  func close() {
    popover?.close()
    currentNote = nil
  }
}
private struct FootnoteContent: View {
  let note: Footnote
  let session: ReaderSession
  let dismiss: () -> Void
  var body: some View {
    let palette = Appearance.shared.palette(dark: session.dark)
    VStack(alignment: .leading, spacing: 12) {
      ScrollView {
        Group {
          if let attributed = note.attributedText {
            Text(attributed)
          } else {
            Text(note.text)
          }
        }.font(noteFont).textSelection(.enabled).lineSpacing(5).frame(
          maxWidth: .infinity, alignment: .leading
        ).padding(.trailing, 4)
      }
      Button("Go to Note") {
        dismiss()
        session.jumpToResource(note.path, fragment: note.fragment)
      }.buttonStyle(.link).font(.system(size: 12))
    }.padding(18).frame(width: 420, height: 300).foregroundStyle(Color(hex: palette.text))
      .background(Color(hex: palette.popover))
      .preferredColorScheme(palette.dark ? .dark : .light)
      .onExitCommand(perform: dismiss)
  }
  var noteFont: Font {
    switch Appearance.shared.font {
    case .charter: .custom("Charter", size: Appearance.shared.size)
    case .georgia: .custom("Georgia", size: Appearance.shared.size)
    case .system: .system(size: Appearance.shared.size)
    default: .system(size: Appearance.shared.size, design: .serif)
    }
  }
}
