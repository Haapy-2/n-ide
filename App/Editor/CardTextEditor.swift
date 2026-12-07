import AppKit
import SwiftUI

/// The one floating text field for writing on a canvas card or text box (PLAN ch.20 #4, C6).
/// The canvas model is untouched while typing: the text is read once when writing ends, so Hangul composition never meets
/// a redraw, a save or a reload. Its undo history is its own, so typing steps don't mix into the canvas's ⌘Z.
struct CardTextEditor: NSViewRepresentable {
  let initialText: String
  let fontSize: CGFloat
  let onFinish: (String) -> Void

  func makeNSView(context: Context) -> CardTextView {
    let view = CardTextView()
    view.string = initialText
    view.font = .systemFont(ofSize: fontSize)
    view.textColor = .ink
    view.insertionPointColor = .accentToken
    view.drawsBackground = false
    view.isRichText = false
    view.allowsUndo = true
    view.textContainerInset = .zero
    view.textContainer?.lineFragmentPadding = 0
    view.isVerticallyResizable = false
    view.isHorizontallyResizable = false
    view.textContainer?.widthTracksTextView = true
    view.textContainer?.heightTracksTextView = true
    view.delegate = view
    view.onFinish = onFinish
    view.setAccessibilityLabel("카드 글")
    DispatchQueue.main.async {
      view.window?.makeFirstResponder(view)
      view.selectAll(nil)
    }
    return view
  }

  func updateNSView(_ view: CardTextView, context: Context) {
    view.onFinish = onFinish
  }

  /// Removed by a click elsewhere (the board closes writing): keep the text, but hand it over after this view update.
  static func dismantleNSView(_ view: CardTextView, coordinator: ()) {
    view.finish(deferred: true)
  }
}

final class CardTextView: NSTextView, NSTextViewDelegate {
  var onFinish: ((String) -> Void)?
  private let ownUndo = UndoManager()
  private var finished = false

  func undoManager(for view: NSTextView) -> UndoManager? { ownUndo }

  /// Esc and ⌘↩ end writing. Esc during composition is the input method's (it cancels the syllable), so it never reaches here.
  override func cancelOperation(_ sender: Any?) { endEditing() }

  override func keyDown(with event: NSEvent) {
    if event.modifierFlags.contains(.command), event.keyCode == 36 {
      endEditing()
      return
    }
    super.keyDown(with: event)
  }

  override func resignFirstResponder() -> Bool {
    let resigned = super.resignFirstResponder()
    if resigned { finish() }
    return resigned
  }

  private func endEditing() {
    finish()
    window?.makeFirstResponder(nil)
  }

  /// Once only. A syllable still being composed is committed first, so it isn't lost.
  func finish(deferred: Bool = false) {
    guard !finished else { return }
    finished = true
    if hasMarkedText() { unmarkText() }
    let text = string
    guard deferred, let onFinish else {
      onFinish?(text)
      return
    }
    DispatchQueue.main.async { onFinish(text) }
  }
}
