import SwiftUI

/// 캔버스 menu: commands for the front design window's canvas (decision 64: every mouse path has a menu path).
/// Everything dims unless a canvas is open there. No default shortcuts; they can be set in Settings → Shortcuts.
struct CanvasCommands: Commands {
  @FocusedValue(\.canvasActions) private var actions

  var body: some Commands {
    let shortcuts = ShortcutStore.shared.settings
    CommandMenu("캔버스") {
      Button(ShortcutCommand.newCard.title) { actions?.newCard?() }
        .keyboardShortcut(shortcuts.shortcut(.newCard))
        .disabled(actions?.newCard == nil)
      Button(ShortcutCommand.newTextBox.title) { actions?.newTextBox?() }
        .keyboardShortcut(shortcuts.shortcut(.newTextBox))
        .disabled(actions?.newTextBox == nil)

      Divider()

      Button(ShortcutCommand.connectObjects.title) { actions?.connect?() }
        .keyboardShortcut(shortcuts.shortcut(.connectObjects))
        .disabled(actions?.connect == nil)
      Button("지우기") { actions?.remove?() }
        .disabled(actions?.remove == nil)
    }
  }
}
