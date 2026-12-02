import AppKit
import SwiftUI

struct NativeSearchField: NSViewRepresentable {
  @Binding var text: String
  let editingChanged: (Bool) -> Void
  let submit: () -> Void
  let cancel: () -> Void
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> NSSearchField {
    let field = NSSearchField()
    field.placeholderString = "Search in Book"
    field.delegate = context.coordinator
    field.sendsSearchStringImmediately = true
    field.sendsWholeSearchString = false
    field.setAccessibilityLabel("Search in book")
    DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
    return field
  }
  func updateNSView(_ view: NSSearchField, context: Context) {
    context.coordinator.parent = self
    if view.stringValue != text { view.stringValue = text }
  }
  @MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {
    var parent: NativeSearchField
    init(_ parent: NativeSearchField) { self.parent = parent }
    func controlTextDidBeginEditing(_ notification: Notification) { parent.editingChanged(true) }
    func controlTextDidEndEditing(_ notification: Notification) { parent.editingChanged(false) }
    func controlTextDidChange(_ notification: Notification) {
      if let field = notification.object as? NSSearchField { parent.text = field.stringValue }
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool
    {
      if command == #selector(NSResponder.insertNewline(_:)) {
        parent.submit()
        return true
      }
      if command == #selector(NSResponder.cancelOperation(_:)) {
        parent.cancel()
        return true
      }
      return false
    }
  }
}
