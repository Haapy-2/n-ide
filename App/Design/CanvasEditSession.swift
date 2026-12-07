import Foundation
import NovelCore

/// Canvas edits with ⌘Z (decision 60): each edit keeps the whole canvas from before it, so undo puts that back in one step,
/// connectors removed with a card included (C10). A drag is one step from press to release.
/// History belongs to one canvas: it is cleared when another plot opens or the file is reloaded from outside.
@MainActor
final class CanvasEditSession {
  let saver: CanvasAutosaver
  weak var undoManager: UndoManager?
  /// Plot title written into the canvas with every edit, so a canvas that loses its tree entry can be named again (L5).
  var title: () -> String = { "" }
  private var gestureBase: CanvasFile?

  init(saver: CanvasAutosaver) {
    self.saver = saver
  }

  var canEdit: Bool { saver.plot != nil && saver.readOnlyReason == nil && !saver.isSwitching && saver.conflict == nil }

  @discardableResult
  func perform(_ name: String, _ change: (inout CanvasFile) -> Void) -> Bool {
    guard canEdit, gestureBase == nil else { return false }
    let before = saver.canvas
    let title = title()
    guard saver.edit({
      change(&$0)
      if $0 != before { $0.title = title }
    }) else { return false }
    register(restoring: before, name: name)
    return true
  }

  func beginGesture() {
    guard canEdit, gestureBase == nil else { return }
    gestureBase = saver.canvas
    saver.beginDrag()
  }

  /// A step inside the gesture; not undoable on its own.
  func updateGesture(_ change: (inout CanvasFile) -> Void) {
    guard gestureBase != nil else { return }
    saver.edit(change)
  }

  func endGesture(_ name: String) {
    guard let base = gestureBase else { return }
    gestureBase = nil
    if base != saver.canvas {
      let title = title()
      saver.edit { $0.title = title }
      register(restoring: base, name: name)
    }
    saver.endDrag()
  }

  func clearHistory() {
    undoManager?.removeAllActions(withTarget: self)
  }

  private func register(restoring value: CanvasFile, name: String) {
    guard let undoManager, let plot = saver.plot else { return }
    undoManager.registerUndo(withTarget: self) { $0.restore(value, plot: plot, name: name) }
    undoManager.setActionName(name)
  }

  private func restore(_ value: CanvasFile, plot: DocumentID, name: String) {
    guard saver.plot == plot, canEdit, gestureBase == nil else { return }
    let current = saver.canvas
    guard saver.edit({ $0 = value }) else { return }
    register(restoring: current, name: name)
  }
}
