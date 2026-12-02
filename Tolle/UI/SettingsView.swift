import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
  @Bindable private var scripture = ScripturePreferences.shared
  @Bindable private var sync = SyncFolder.shared
  @Bindable private var library = TranslationLibrary.shared
  @State private var importing = false
  @State private var importError: String?
  @State private var imported: String?
  var body: some View {
    Form {
      Section("Scripture") {
        Toggle("Link Scripture references", isOn: $scripture.linkReferences)
        Picker(
          "Default translation",
          selection: Binding(
            get: {
              library.available.contains(scripture.defaultTranslation)
                ? scripture.defaultTranslation : .kjv
            }, set: { scripture.defaultTranslation = $0 })
        ) {
          ForEach(library.available) { translation in
            Text(translation.rawValue).tag(translation)
          }
        }
        Button(importing ? "Importing…" : "Import Translation…") { chooseTranslation() }
          .disabled(importing || library.loading)
        Text(
          "Bundled: KJV and BSB. Imported translations are stored on this Mac. You are responsible for the right to use any text you import."
        )
        .font(.caption).foregroundStyle(.secondary)
        if let imported { Text(imported).font(.caption).foregroundStyle(.secondary) }
        if let error = library.error {
          Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
        }
        if !ScriptureScripts.available {
          Text("Scripture reference data couldn't be loaded.").font(.caption).foregroundStyle(
            .secondary)
        }
      }
      Section("Sync") {
        LabeledContent("Sync Folder") {
          HStack {
            Text(sync.folder?.lastPathComponent ?? "None").foregroundStyle(.secondary)
            Button("Choose…") { sync.choose() }
          }
        }
        Text(sync.status).font(.caption).foregroundStyle(.secondary)
        if sync.folder != nil { Button("Use Local Data Only") { sync.disconnect() } }
        Text(
          "On your other Mac, choose the same folder in iCloud Drive. Books stay wherever you keep them."
        ).font(.callout).foregroundStyle(.secondary)
      }
    }.formStyle(.grouped).padding(12).frame(width: 460, height: 520)
      .task { await library.loadImports() }
      .alert(
        "Translation could not be imported",
        isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })
      ) {
        Button("OK") { importError = nil }
      } message: {
        Text(importError ?? "")
      }
  }
  private func chooseTranslation() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.title = "Import Translation"
    panel.prompt = "Import"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    importing = true
    imported = nil
    Task {
      defer { importing = false }
      do {
        let id = try await library.importFile(url)
        scripture.defaultTranslation = id
        imported = "Imported \(library.names[id] ?? id.rawValue)."
      } catch { importError = error.localizedDescription }
    }
  }
}
