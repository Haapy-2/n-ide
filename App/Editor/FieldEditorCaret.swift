import AppKit

/// Gliding caret for every one-line field (SwiftUI `TextField`s are NSTextFields edited by their window's shared field editor).
/// The field editor isn't our class, so it's followed through notifications: its own caret is made clear and a `CaretLayer`
/// is placed on it at the caret position after every selection change.
@MainActor
final class FieldEditorCaret: NSObject {
  static let shared = FieldEditorCaret()

  private struct Attached {
    weak var editor: NSTextView?
    let layer: CaretLayer
    var shownFor: (range: NSRange, length: Int)?
  }

  private var attached: [ObjectIdentifier: Attached] = [:]

  func start() {
    let center = NotificationCenter.default
    center.addObserver(self, selector: #selector(selectionChanged(_:)), name: NSTextView.didChangeSelectionNotification, object: nil)
    center.addObserver(self, selector: #selector(editingEnded(_:)), name: NSText.didEndEditingNotification, object: nil)
    center.addObserver(self, selector: #selector(deactivated(_:)), name: NSWindow.didResignKeyNotification, object: nil)
    center.addObserver(self, selector: #selector(deactivated(_:)), name: NSApplication.didResignActiveNotification, object: nil)
    center.addObserver(self, selector: #selector(windowBecameKey(_:)), name: NSWindow.didBecomeKeyNotification, object: nil)
  }

  @objc private func selectionChanged(_ note: Notification) {
    guard let editor = note.object as? NSTextView, editor.isFieldEditor else { return }
    update(editor)
  }

  @objc private func editingEnded(_ note: Notification) {
    guard let editor = note.object as? NSTextView, editor.isFieldEditor else { return }
    hide(editor)
  }

  @objc private func deactivated(_ note: Notification) {
    hideAll()
  }

  @objc private func windowBecameKey(_ note: Notification) {
    guard let window = note.object as? NSWindow, let editor = window.firstResponder as? NSTextView, editor.isFieldEditor
    else { return }
    update(editor)
  }

  private func update(_ editor: NSTextView) {
    var entry = attachment(for: editor)
    let range = editor.selectedRange()
    guard range.length == 0, editor.window?.isKeyWindow == true, editor.window?.firstResponder === editor,
      let rect = caretRect(in: editor, at: range.location)
    else {
      entry.layer.hide()
      entry.shownFor = nil
      attached[ObjectIdentifier(editor)] = entry
      return
    }
    let state = (range: range, length: (editor.string as NSString).length)
    let moved = entry.shownFor.map { $0.range != state.range || $0.length != state.length } ?? false
    entry.shownFor = state
    attached[ObjectIdentifier(editor)] = entry
    entry.layer.show([rect], animated: moved && !CaretLayer.isMouse(NSApp.currentEvent))
  }

  private func hide(_ editor: NSTextView) {
    guard var entry = attached[ObjectIdentifier(editor)] else { return }
    entry.layer.hide()
    entry.shownFor = nil
    attached[ObjectIdentifier(editor)] = entry
  }

  private func hideAll() {
    attached = attached.filter { $0.value.editor != nil }
    for editor in attached.values.compactMap(\.editor) { hide(editor) }
  }

  private func attachment(for editor: NSTextView) -> Attached {
    if let entry = attached[ObjectIdentifier(editor)], entry.editor === editor { return entry }
    let color = editor.insertionPointColor ?? .textColor
    // The system caret stays (it decides nothing here) but becomes invisible; the layer shows the caret in its color.
    editor.insertionPointColor = .clear
    let entry = Attached(editor: editor, layer: CaretLayer(in: editor, color: color))
    attached[ObjectIdentifier(editor)] = entry
    return entry
  }

  /// Caret rect in the editor's own coordinates. `firstRect` works for both TextKit 1 and 2 field editors.
  private func caretRect(in editor: NSTextView, at location: Int) -> NSRect? {
    guard let window = editor.window else { return nil }
    let screen = editor.firstRect(forCharacterRange: NSRange(location: location, length: 0), actualRange: nil)
    guard !screen.isEmpty || screen.height > 0 else { return nil }
    let rect = editor.convert(window.convertFromScreen(screen), from: nil)
    return NSRect(x: rect.minX.rounded(), y: rect.minY.rounded(), width: 2, height: rect.height.rounded())
  }
}
