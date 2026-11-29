import AppKit
import NovelCore

/// ⌥-click adds a caret at the clicked spot (VS Code). The carets join the same multi-cursor session as ⌘D, so typing, moving,
/// deleting and Esc (back to the frontmost spot) work the same way. ⌥-drag is left to `NSTextView` (rectangular selection).
extension ManuscriptTextView {

  /// Whether this mouse-down is a plain ⌥-click that should add a caret. Waits for the button's next event:
  /// a drag means the user wants `NSTextView`'s rectangular selection instead.
  func isOptionClick(_ event: NSEvent) -> Bool {
    guard multiCursorEnabled, event.clickCount == 1,
      event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .option,
      let next = window?.nextEvent(
        matching: [.leftMouseUp, .leftMouseDragged], until: .distantFuture, inMode: .eventTracking, dequeue: false)
    else { return false }
    return next.type == .leftMouseUp
  }

  func addCaret(at event: NSEvent) {
    window?.makeFirstResponder(self)
    addCaret(at: characterIndexForInsertion(at: convert(event.locationInWindow, from: nil)))
  }

  /// Add a caret before character `index`. A spot already there just stays (spots merge). On a picture line it goes before or after it.
  func addCaret(at index: Int) {
    finishComposition()
    let proposed = NSRange(location: index, length: 0)
    let spot = selectionKeepingImageLinesWhole(proposed, from: proposed)
    let current = multiCursor?.cursor.ranges ?? [selectedRange()]
    if let session = multiCursor {
      guard current.count < MultiCursor.limit else {
        return onNotice("커서는 \(MultiCursor.limit.formatted())개까지 만들 수 있어요")
      }
      session.cursor.place(current + [spot])
    } else {
      guard let cursor = MultiCursor(ranges: current + [spot], wholeWord: false) else { return }
      onEnterMultiCursor()
      multiCursor = MultiCursorSession(cursor: cursor)
    }
    selectPrimary()
    showCaretsNow()
    needsDisplay = true
  }

  /// The system redraws its caret only when the leading spot moves, so a caret added elsewhere is shown here.
  /// With a selected leading spot the system draws no caret at all; the other carets are shown directly.
  private func showCaretsNow() {
    guard let ranges = multiCursorRanges else { return }
    if ranges[0].length == 0 {
      updateInsertionPointStateAndRestartTimer(true)
    } else {
      let extras = extraCaretRects()
      if extras.isEmpty { hideCaret() } else { caretLayer.show(extras, animated: false) }
    }
  }
}
