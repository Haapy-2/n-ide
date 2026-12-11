import AppKit
import NovelCore

/// One card, text box or unknown object on the canvas board (mockup `docs/mockups/jieum.html` "설계 창"). The layer sits
/// in canvas coordinates; the board's world layer scales it, and `contentsScale` follows the zoom so text stays sharp.
/// Core Animation calls it on the main thread (no asynchronous drawing); it is nonisolated only because CALayer is.
nonisolated final class CanvasObjectLayer: CALayer {
  static let cardPadding = NSEdgeInsets(top: 10, left: 12, bottom: 9, right: 12)

  private(set) var object: CanvasObject
  private let ring = CALayer()
  var isSelected = false {
    didSet { if isSelected != oldValue { ring.isHidden = !isSelected } }
  }
  /// The floating text field covers the object while writing, so the text isn't drawn underneath.
  var isWriting = false {
    didSet { if isWriting != oldValue { setNeedsDisplay() } }
  }

  /// Off when zoomed far out: no text and no backing image, only the background color.
  var detailed = true {
    didSet {
      // Turning detail back on is redrawn by the board, a few layers per frame.
      if !detailed { contents = nil }
    }
  }

  init(_ object: CanvasObject) {
    self.object = object
    super.init()
    anchorPoint = .zero
    cornerRadius = 6
    masksToBounds = false
    needsDisplayOnBoundsChange = true
    ring.borderWidth = 2
    ring.cornerRadius = 8
    ring.isHidden = true
    addSublayer(ring)
    place()
  }

  override init(layer: Any) {
    let other = layer as! CanvasObjectLayer
    object = other.object
    super.init(layer: layer)
  }

  required init?(coder: NSCoder) { fatalError() }

  /// Returns true when the fill changed; the board then calls `applyColors` inside its appearance.
  @discardableResult
  func update(_ object: CanvasObject) -> Bool {
    guard object != self.object else { return false }
    let redraw = object.text != self.object.text || object.kind != self.object.kind
      || object.frame.width != self.object.frame.width || object.frame.height != self.object.frame.height
    let recolor = object.color != self.object.color || object.kind != self.object.kind
    self.object = object
    place()
    if redraw { setNeedsDisplay() }
    return recolor
  }

  private func place() {
    bounds = CGRect(x: 0, y: 0, width: object.frame.width, height: object.frame.height)
    position = CGPoint(x: object.frame.x, y: object.frame.y)
    setAffineTransform(object.rotation == 0 ? .identity : CGAffineTransform(rotationAngle: object.rotation * .pi / 180))
    ring.frame = bounds.insetBy(dx: -2, dy: -2)
  }

  /// Colors are resolved for the board's appearance; called again when light/dark changes.
  func applyColors() {
    backgroundColor = object.kind == .card ? Self.cardFill(object.color).cgColor : nil
    borderColor = NSColor.ruleToken.cgColor
    borderWidth = isKnown ? 0 : 1
    ring.borderColor = NSColor.accentToken.cgColor
    setNeedsDisplay()
  }

  private var isKnown: Bool { object.kind == .card || object.kind == .textBox }

  override func display() {
    guard detailed else { return }
    super.display()
  }

  override func draw(in context: CGContext) {
    guard !isWriting else { return }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    defer { NSGraphicsContext.restoreGraphicsState() }
    guard isKnown else {
      NSAttributedString(
        string: "이 앱에서 아직 못 보여 주는 물체예요",
        attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.inkMuted]
      ).draw(in: bounds.insetBy(dx: 8, dy: 8))
      return
    }
    let card = object.kind == .card
    let padding = card ? Self.cardPadding : NSEdgeInsets()
    let area = CGRect(
      x: padding.left, y: padding.top, width: bounds.width - padding.left - padding.right,
      height: bounds.height - padding.top - padding.bottom)
    Self.text(for: object).draw(with: area, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
  }

  /// First line semibold, the rest muted, as in the mockup.
  static func text(for object: CanvasObject) -> NSAttributedString {
    let card = object.kind == .card
    let lines = split(object.text)
    let result = NSMutableAttributedString()
    let style = NSMutableParagraphStyle()
    style.lineSpacing = card ? 4 : 2
    style.paragraphSpacing = card ? 3 : 2
    if !lines.first.isEmpty {
      result.append(
        NSAttributedString(
          string: lines.first,
          attributes: [
            .font: NSFont.systemFont(ofSize: card ? 12 : 15, weight: .semibold), .foregroundColor: NSColor.ink,
            .paragraphStyle: style,
          ]))
    }
    if !lines.rest.isEmpty {
      if result.length > 0 { result.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: style])) }
      result.append(
        NSAttributedString(
          string: lines.rest,
          attributes: [
            .font: NSFont.systemFont(ofSize: card ? 12 : 11),
            .foregroundColor: card ? NSColor.inkMutedOnTint : NSColor.inkMuted, .paragraphStyle: style,
          ]))
    }
    return result
  }

  /// Height that shows all of `text` at the object's width, as the mockup's cards grow with their text (gap D3).
  /// nil when there is nothing to fit, so an empty card keeps its size.
  static func fittedHeight(for object: CanvasObject, text: String) -> Double? {
    guard object.kind == .card || object.kind == .textBox,
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    var sized = object
    sized.text = text
    let padding = object.kind == .card ? cardPadding : NSEdgeInsets()
    let width = object.frame.width - padding.left - padding.right
    let box = Self.text(for: sized).boundingRect(
      with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin])
    return (box.height + padding.top + padding.bottom).rounded(.up)
  }

  /// First line is the title; the rest is the body.
  static func split(_ text: String) -> (first: String, rest: String) {
    guard let newline = text.firstIndex(of: "\n") else { return (text, "") }
    return (String(text[..<newline]), String(text[text.index(after: newline)...]))
  }

  /// What VoiceOver reads for one object: "카드 · 첫 줄" (decision 64).
  static func accessibilityName(_ object: CanvasObject) -> String {
    let kind =
      switch object.kind {
      case .card: "카드"
      case .textBox: "글 상자"
      case .connector: "선"
      default: "모르는 물체"
      }
    let first = split(object.text).first
    return first.isEmpty ? kind : "\(kind) · \(first)"
  }

  /// Card fill for a palette token: `canvasCard` (gray) or `canvasCard<Token>` in Colors.xcassets.
  static func cardFill(_ color: String?) -> NSColor {
    let token = CanvasPalette.shown(color)
    guard token != CanvasPalette.gray else { return .canvasCard }
    return NSColor(named: "canvasCard" + token.prefix(1).uppercased() + token.dropFirst()) ?? .canvasCard
  }
}

/// One connector (decision 70, 73): the shaft, dashed when asked, and a solid arrowhead that grows with the width.
/// The shaft stops at the arrowhead's base so a wide line doesn't poke out past the tip.
nonisolated final class CanvasLineLayer: CAShapeLayer {
  private let head = CAShapeLayer()
  private var drawn: (start: CanvasPoint, end: CanvasPoint, style: CanvasLineStyle)?
  var isSelected = false

  override init() {
    super.init()
    fillColor = nil
    lineCap = .butt
    head.lineJoin = .miter
    addSublayer(head)
  }

  override init(layer: Any) {
    super.init(layer: layer)
  }

  required init?(coder: NSCoder) { fatalError() }

  /// Redraws only when the ends or the style changed.
  func shape(_ ends: (start: CanvasPoint, end: CanvasPoint), _ style: CanvasLineStyle) {
    if let drawn, drawn.start == ends.start, drawn.end == ends.end, drawn.style == style { return }
    drawn = (ends.start, ends.end, style)
    let width = style.drawnWidth
    let start = CGPoint(x: ends.start.x, y: ends.start.y)
    let end = CGPoint(x: ends.end.x, y: ends.end.y)
    let angle = atan2(end.y - start.y, end.x - start.x)
    let length = 5 + 1.5 * width
    let spread: CGFloat = .pi / 7
    let distance = hypot(end.x - start.x, end.y - start.y)
    let back = style.arrow ? min(length * cos(spread), distance) : 0
    let shaft = CGMutablePath()
    shaft.move(to: start)
    shaft.addLine(to: CGPoint(x: end.x - back * cos(angle), y: end.y - back * sin(angle)))
    path = shaft
    lineDashPattern = style.dashed ? [NSNumber(value: 2.3 * width), NSNumber(value: 3 * width)] : nil
    if style.arrow {
      let tip = CGMutablePath()
      tip.move(to: end)
      tip.addLine(to: CGPoint(x: end.x - length * cos(angle - spread), y: end.y - length * sin(angle - spread)))
      tip.addLine(to: CGPoint(x: end.x - length * cos(angle + spread), y: end.y - length * sin(angle + spread)))
      tip.closeSubpath()
      head.path = tip
    } else {
      head.path = nil
    }
    applyWidth()
  }

  /// Colors are resolved for the board's appearance; called again when light/dark or the selection changes.
  func applyColors() {
    let color = (isSelected ? NSColor.accentToken : NSColor.canvasLine).cgColor
    strokeColor = color
    head.fillColor = color
    head.strokeColor = color
    applyWidth()
  }

  private func applyWidth() {
    let width = drawn?.style.drawnWidth ?? CanvasLineStyle.defaultWidth
    lineWidth = isSelected ? max(width, 2) : width
    head.lineWidth = 1
  }
}
