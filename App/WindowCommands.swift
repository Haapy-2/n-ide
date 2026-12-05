import SwiftUI

/// Window menu: writing window (⌘1), design window (⌘2) and side by side (⌥⌘2) of the front project (PLAN ch.20 #0).
/// Opening a window whose project already has one brings that window to the front instead.
struct WindowCommands: Commands {
  @FocusedValue(\.projectWindowURL) private var url
  @Environment(\.openWindow) private var openWindow

  var body: some Commands {
    let shortcuts = ShortcutStore.shared.settings
    CommandGroup(after: .windowArrangement) {
      Divider()
      Button(ShortcutCommand.writingWindow.title) {
        if let url { openWindow(id: AppScene.workspace, value: url) }
      }
      .keyboardShortcut(shortcuts.shortcut(.writingWindow))
      .disabled(url == nil)
      Button(ShortcutCommand.designWindow.title) {
        if let url { openWindow(id: AppScene.design, value: url) }
      }
      .keyboardShortcut(shortcuts.shortcut(.designWindow))
      .disabled(url == nil)
      Button(ShortcutCommand.sideBySide.title) {
        guard let url else { return }
        ProjectWindowPlacement.shared.toggleSideBySide(url) { openWindow(id: AppScene.design, value: url) }
      }
      .keyboardShortcut(shortcuts.shortcut(.sideBySide))
      .disabled(url == nil)
    }
  }
}

extension FocusedValues {
  /// Project folder of the front writing or design window. nil in the picker and Settings.
  @Entry var projectWindowURL: URL?
}
