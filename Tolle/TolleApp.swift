import SwiftUI

@main
struct TolleApp: App {
  @NSApplicationDelegateAdaptor(TolleAppDelegate.self) private var appDelegate
  var body: some Scene {
    DocumentGroup(viewing: EPUBDocument.self) { file in
      BookWindow(document: file.document, fileURL: file.fileURL)
        .task { await TranslationLibrary.shared.loadImports() }
    }
    .defaultSize(width: ReaderWindowSizing.defaultWidth, height: ReaderWindowSizing.defaultHeight)
    .commands { ReaderCommands() }
    Settings { SettingsView() }
  }
}
