import AppKit
import XCTest
@testable import NovelEditor

/// Caret height. Drawing itself needs the window in front, so it's checked by hand.
@MainActor
final class InsertionCaretTests: XCTestCase {
  private func makeEditor(_ style: EditorStyle = EditorStyle()) -> ManuscriptTextView {
    let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 1100, height: 700))
    let textView = ManuscriptTextView.make()
    scrollView.documentView = textView
    textView.setFrameSize(NSSize(width: 1100, height: 700))
    textView.style = style
    textView.replaceAllText(with: "가나다\n라마바")
    textView.layoutManager?.ensureLayout(for: textView.textContainer!)
    return textView
  }

  /// A line-height rect starting at the top of the second line, like the caret rect the system provides.
  private func secondLineRect(_ textView: ManuscriptTextView) -> NSRect {
    let layoutManager = textView.layoutManager!
    let glyph = layoutManager.glyphIndexForCharacter(at: 4)
    var line = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
    line.origin.y += textView.textContainerOrigin.y
    line.origin.x = textView.textContainerOrigin.x
    line.size.width = 1
    line.size.height = textView.style.lineHeight
    return line
  }

  func testHeightIsFontSizePlusTwentyPercent() {
    for size: CGFloat in [13, 17, 24] {
      var style = EditorStyle()
      style.fontSize = size
      let textView = makeEditor(style)
      let caret = textView.caretRect(in: secondLineRect(textView))
      XCTAssertEqual(caret.height, (size * 1.2).rounded(), "글자 크기 \(size)")
    }
  }

  /// The caret's middle aligns within 1 pt of the middle of that line's (Hangul) glyph body.
  func testCaretIsCenteredOnGlyphs() {
    let textView = makeEditor()
    let line = secondLineRect(textView)
    let caret = textView.caretRect(in: line)
    let baseline = line.minY + textView.emptyLineBaselineFromTop
    let font = textView.style.font
    let glyphCenter = baseline - (font.ascender + font.descender) / 2
    XCTAssertEqual(caret.midY, glyphCenter, accuracy: 1)
    XCTAssertGreaterThanOrEqual(caret.minY, line.minY)
    XCTAssertLessThanOrEqual(caret.maxY, line.maxY)
    XCTAssertEqual(caret.minX, line.minX)
    XCTAssertEqual(caret.width, 2)
  }

  /// The caret layer follows where the system puts the caret, hides on turn-off, and on deactivation of the app (not of other windows).
  func testCaretLayerFollowsSystemCaret() {
    let textView = makeEditor()
    let first = secondLineRect(textView)
    var second = first
    second.origin.x += 40
    textView.drawInsertionPoint(in: first, color: .red, turnedOn: true)
    XCTAssertEqual(textView.caretLayer.shownRects, [textView.caretRect(in: first)])
    textView.drawInsertionPoint(in: second, color: .red, turnedOn: true)
    XCTAssertEqual(textView.caretLayer.shownRects, [textView.caretRect(in: second)])
    textView.drawInsertionPoint(in: second, color: .red, turnedOn: false)
    XCTAssertFalse(textView.caretLayer.isShown)
    textView.drawInsertionPoint(in: first, color: .red, turnedOn: true)
    XCTAssertTrue(textView.caretLayer.isShown)
    NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: NSWindow())
    XCTAssertTrue(textView.caretLayer.isShown)
    NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: NSApp)
    XCTAssertFalse(textView.caretLayer.isShown)
  }

  /// A caret moved by a selection change glides, even when the system first reports the new selection at the old rect (typing).
  /// The same caret moved by layout alone (window resize) jumps.
  func testGlidesOnlyWhenSelectionMoves() {
    let textView = makeEditor()
    let first = secondLineRect(textView)
    var second = first
    second.origin.x += 40
    textView.setSelectedRange(NSRange(location: 4, length: 0))
    textView.drawInsertionPoint(in: first, color: .red, turnedOn: true)
    textView.setSelectedRange(NSRange(location: 5, length: 0))
    textView.drawInsertionPoint(in: first, color: .red, turnedOn: true)
    textView.drawInsertionPoint(in: second, color: .red, turnedOn: true)
    XCTAssertNotNil(textView.caretLayer.carets[0].animation(forKey: "move"), "선택이 바뀌어 옮겨 가면 미끄러진다")

    var third = second
    third.origin.x += 40
    textView.drawInsertionPoint(in: third, color: .red, turnedOn: true)
    XCTAssertNil(textView.caretLayer.carets[0].animation(forKey: "move"), "선택이 그대로면 바로 옮긴다")
  }

  /// A caret placed by clicking jumps; keys glide.
  func testMouseEventsMakeCaretJump() {
    func event(_ type: NSEvent.EventType) -> NSEvent? {
      NSEvent.mouseEvent(
        with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
        eventNumber: 0, clickCount: 1, pressure: 1)
    }
    XCTAssertTrue(CaretLayer.isMouse(event(.leftMouseDown)))
    XCTAssertTrue(CaretLayer.isMouse(event(.leftMouseUp)))
    XCTAssertTrue(CaretLayer.isMouse(event(.leftMouseDragged)))
    let key = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
      characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)
    XCTAssertFalse(CaretLayer.isMouse(key))
    XCTAssertFalse(CaretLayer.isMouse(nil))
  }

  /// Selecting text hides the caret; the system stops reporting it without turning it off.
  func testSelectionHidesCaret() {
    let textView = makeEditor()
    textView.drawInsertionPoint(in: secondLineRect(textView), color: .red, turnedOn: true)
    textView.setSelectedRange(NSRange(location: 4, length: 2))
    XCTAssertFalse(textView.caretLayer.isShown)
  }

  /// Even at the tightest line spacing (1.4), the caret doesn't leave the line rect.
  func testStaysInsideTightLine() {
    var style = EditorStyle()
    style.fontSize = 24
    style.lineSpacing = 1.4
    let textView = makeEditor(style)
    let line = secondLineRect(textView)
    let caret = textView.caretRect(in: line)
    XCTAssertGreaterThanOrEqual(caret.minY, line.minY)
    XCTAssertLessThanOrEqual(caret.maxY, line.maxY)
  }
}
