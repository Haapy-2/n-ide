import NovelCore
import SwiftUI

/// 캔버스 menu: commands for the front design window's canvas (decision 64: every mouse path has a menu path).
/// Everything dims unless a canvas is open there. Only zoom has default shortcuts (the usual ⌘= ⌘- ⌘0); the rest can be
/// set in Settings → Shortcuts. ⌫ deletes from the board itself.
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
      Menu("색") {
        ForEach(CanvasPalette.tokens, id: \.self) { token in
          Toggle(
            CanvasColors.name(token),
            isOn: Binding(get: { actions?.currentColor == token }, set: { _ in actions?.setColor?(token) }))
        }
      }
      .disabled(actions?.setColor == nil)
      Menu("선") {
        let choices = actions?.lineChoices
        ForEach(CanvasLineChoices.routes, id: \.0) { route, name in
          Toggle(
            name,
            isOn: Binding(get: { choices?.route == route }, set: { _ in actions?.setLineStyle? { $0.route = route } }))
        }
        Button("모양 되돌리기") { actions?.resetShape?() }
          .disabled(actions?.resetShape == nil)
        Divider()
        Toggle(
          "점선",
          isOn: Binding(
            get: { choices?.dashed == true },
            set: { on in actions?.setLineStyle? { $0.dashed = on } }))
        Toggle(
          "화살표",
          isOn: Binding(
            get: { choices?.arrow == true },
            set: { on in actions?.setLineStyle? { $0.arrow = on } }))
        Divider()
        ForEach(CanvasLineStyle.widths, id: \.self) { width in
          Toggle(
            CanvasLineChoices.widthName(width),
            isOn: Binding(get: { choices?.width == width }, set: { _ in actions?.setLineStyle? { $0.width = width } }))
        }
      }
      .disabled(actions?.setLineStyle == nil)

      Divider()

      Button(ShortcutCommand.zoomIn.title) { actions?.zoomIn?() }
        .keyboardShortcut(shortcuts.shortcut(.zoomIn))
        .disabled(actions?.zoomIn == nil)
      Button(ShortcutCommand.zoomOut.title) { actions?.zoomOut?() }
        .keyboardShortcut(shortcuts.shortcut(.zoomOut))
        .disabled(actions?.zoomOut == nil)
      Button(ShortcutCommand.actualSize.title) { actions?.actualSize?() }
        .keyboardShortcut(shortcuts.shortcut(.actualSize))
        .disabled(actions?.actualSize == nil)
      Button(ShortcutCommand.fitAll.title) { actions?.fitAll?() }
        .keyboardShortcut(shortcuts.shortcut(.fitAll))
        .disabled(actions?.fitAll == nil)
    }
  }
}
