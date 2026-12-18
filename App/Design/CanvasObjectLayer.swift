import AppKit
import NovelCore

/// One card, text box or unknown object on the canvas board (mockup `docs/mockups/jieum.html` "설계 창"). The layer sits
/// in canvas coordinates; the board's world layer scales it, and `contentsScale` follows the zoom so text stays sharp.
/// Core Animation calls it on the main thread (no asynchronous drawing); it is nonisolated only because CALayer is.
nonisolated final class CanvasObjectLayer: CALayer {
  static let cardPadding = NSEdgeInsets(top: 10, left: 12, bottom: 9, right: 12)
  /// The "↗ 22화 제목" / "↗ 1화 · 3화" row under a linked card's text (mockup `.pcard .link`).
  static let linkRowHeight: CGFloat = 19
  private static var linkFont: NSFont { .systemFont(ofSize: 11) }

  private(set) var object: CanvasObject
  private let ring = CALayer()
  var isSelected = false {
    didSet { if isSelected != oldValue { ring.isHidden = !isSelected } }
  }
  /// The floating text field covers the object while writing, so the text isn't drawn underneath.
  var isWriting = false {
    didSet { if isWriting != oldValue { setNeedsDisplay() } }
  }

  /// Linked episodes as shown ("3화"), in episode order; the board works them out from the project.
  var linkLabels: [String] = [] {
    didSet { if linkLabels != oldValue { setNeedsDisplay() } }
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
    let links = card ? linkLabels : []
    let area = CGRect(
      x: padding.left, y: padding.top, width: bounds.width - padding.left - padding.right,
      height: bounds.height - padding.top - padding.bottom - (links.isEmpty ? 0 : Self.linkRowHeight))
    Self.text(for: object).draw(with: area, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    guard !links.isEmpty else { return }
    let row = Self.linkRow(in: bounds)
    let muted: [NSAttributedString.Key: Any] = [.font: Self.linkFont, .foregroundColor: NSColor.inkMutedOnTint]
    NSAttributedString(string: "↗", attributes: muted).draw(at: row.origin)
    let layout = Self.linkLayout(links, in: bounds)
    for (index, rect) in layout.rects.enumerated() {
      if index > 0 {
        NSAttributedString(string: "·", attributes: muted).draw(at: CGPoint(x: rect.minX - Self.linkGap + 3, y: row.minY))
      }
      var underlined = muted
      underlined[.underlineStyle] = NSUnderlineStyle.single.rawValue
      NSAttributedString(string: links[index], attributes: underlined)
        .draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
    if let more = layout.more {
      NSAttributedString(string: more.text, attributes: muted).draw(at: more.rect.origin)
    }
  }

  private static let linkGap: CGFloat = 12

  private static func linkRow(in bounds: CGRect) -> CGRect {
    CGRect(
      x: cardPadding.left, y: bounds.height - cardPadding.bottom - 15, width: bounds.width - cardPadding.left - cardPadding.right,
      height: 15)
  }

  private static func width(_ text: String) -> CGFloat {
    NSAttributedString(string: text, attributes: [.font: linkFont]).size().width.rounded(.up)
  }

  /// Where each link label sits in the layer, for drawing and for clicks. A lone label too wide is cut short;
  /// with several, the ones that don't fit become "외 n" (decision 91).
  static func linkLayout(_ labels: [String], in bounds: CGRect) -> (rects: [CGRect], more: (text: String, rect: CGRect)?) {
    let row = linkRow(in: bounds)
    let start = row.minX + width("↗ ")
    if labels.count == 1 {
      let rect = CGRect(x: start, y: row.minY, width: max(0, min(width(labels[0]), row.maxX - start)), height: row.height)
      return ([rect], nil)
    }
    var x = start
    var rects: [CGRect] = []
    for (index, label) in labels.enumerated() {
      let labelWidth = width(label)
      let left = labels.count - index - 1
      let reserve = left > 0 ? linkGap + width("외 \(left)") : 0
      guard x + labelWidth + reserve <= row.maxX + 0.5 else { break }
      rects.append(CGRect(x: x, y: row.minY, width: labelWidth, height: row.height))
      x += labelWidth + linkGap
    }
    guard rects.count < labels.count else { return (rects, nil) }
    let text = "외 \(labels.count - rects.count)"
    return (rects, (text, CGRect(x: rects.isEmpty ? start : x, y: row.minY, width: width(text), height: row.height)))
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
  static func fittedHeight(for object: CanvasObject, text: String, linkLabels: [String] = []) -> Double? {
    guard object.kind == .card || object.kind == .textBox,
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    var sized = object
    sized.text = text
    let padding = object.kind == .card ? cardPadding : NSEdgeInsets()
    let width = object.frame.width - padding.left - padding.right
    let box = Self.text(for: sized).boundingRect(
      with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin])
    let links = object.kind == .card && !linkLabels.isEmpty ? linkRowHeight : 0
    return (box.height + padding.top + padding.bottom + links).rounded(.up)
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
  private var drawn: (path: CanvasLinePath, style: CanvasLineStyle)?
  var isSelected = false

  override init() {
    super.init()
    fillColor = nil
    lineCap = .butt
    lineJoin = .round
    head.lineJoin = .miter
    addSublayer(head)
  }

  override init(layer: Any) {
    super.init(layer: layer)
  }

  required init?(coder: NSCoder) { fatalError() }

  /// Redraws only when the shape or the style changed. The shaft stops at the arrowhead's base so a wide line doesn't
  /// poke out past its tip; the head points the way the line arrives.
  func shape(_ line: CanvasLinePath, _ style: CanvasLineStyle) {
    if let drawn, drawn.path == line, drawn.style == style { return }
    drawn = (line, style)
    let width = style.drawnWidth
    let end = CGPoint(x: line.end.x, y: line.end.y)
    let way = line.arrival
    let angle = atan2(way.y, way.x)
    let length = 5 + 1.5 * width
    let spread: CGFloat = .pi / 7
    let points: [CanvasPoint]
    switch line {
    case .polyline(let all), .curve(let all): points = all
    }
    let tail = points.count > 1 ? points[points.count - 2] : line.start
    let room: CGFloat
    if case .curve = line {
      room = hypot(end.x - line.start.x, end.y - line.start.y)
    } else {
      room = hypot(end.x - tail.x, end.y - tail.y)
    }
    let back = style.arrow ? min(length * cos(spread), room) : 0
    let base = CGPoint(x: end.x - back * cos(angle), y: end.y - back * sin(angle))
    let shaft = CGMutablePath()
    shaft.move(to: CGPoint(x: line.start.x, y: line.start.y))
    switch line {
    case .polyline:
      for point in points.dropFirst().dropLast() { shaft.addLine(to: CGPoint(x: point.x, y: point.y)) }
      shaft.addLine(to: base)
    case .curve:
      // The last piece ends at the arrow's base, its control point moved along with it so the direction stays.
      var index = 1
      while index + 2 < points.count {
        let isLast = index + 2 == points.count - 1
        let shift = isLast ? CGPoint(x: base.x - end.x, y: base.y - end.y) : .zero
        shaft.addCurve(
          to: isLast ? base : CGPoint(x: points[index + 2].x, y: points[index + 2].y),
          control1: CGPoint(x: points[index].x, y: points[index].y),
          control2: CGPoint(x: points[index + 1].x + shift.x, y: points[index + 1].y + shift.y))
        index += 3
      }
    }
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

/// Side dots of the hovered card, and the line being drawn from one of them (decision 70, 21장 6번). Lives in canvas
/// coordinates above the objects; dots keep one size on screen whatever the zoom.
nonisolated final class CanvasConnectLayer: CALayer {
  static let dotSize: CGFloat = 8
  let rubber = CanvasLineLayer()
  private var dots: [CAShapeLayer] = []
  /// The selected line's handles (21장 7번): a curve's middle, an elbow's two corners and the middle between them.
  private var handles: [CAShapeLayer] = []

  override init() {
    super.init()
    anchorPoint = .zero
    addSublayer(rubber)
    rubber.isHidden = true
    for _ in 0..<3 {
      let handle = CAShapeLayer()
      handle.isHidden = true
      handles.append(handle)
      addSublayer(handle)
    }
    for _ in 0..<4 {
      let dot = CAShapeLayer()
      dot.lineWidth = 1.5
      dot.isHidden = true
      dots.append(dot)
      addSublayer(dot)
    }
  }

  override init(layer: Any) {
    super.init(layer: layer)
  }

  required init?(coder: NSCoder) { fatalError() }

  /// Dots at `points` (up to four); the ones in `snapped` are filled with the accent. Empty hides them all.
  func showDots(_ points: [CanvasPoint], snapped: Set<Int> = [], scale: Double) {
    let size = Self.dotSize / scale
    for (index, dot) in dots.enumerated() {
      guard index < points.count else {
        dot.isHidden = true
        continue
      }
      dot.isHidden = false
      dot.lineWidth = 1.5 / scale
      dot.path = CGPath(
        ellipseIn: CGRect(x: points[index].x - size / 2, y: points[index].y - size / 2, width: size, height: size),
        transform: nil)
      dot.setValue(snapped.contains(index), forKey: "snapped")
    }
    applyColors()
  }

  /// Square handles, so they read differently from the round side dots.
  func showHandles(_ points: [CanvasPoint], scale: Double) {
    let size = Self.dotSize / scale
    for (index, handle) in handles.enumerated() {
      guard index < points.count else {
        handle.isHidden = true
        continue
      }
      handle.isHidden = false
      handle.lineWidth = 1.5 / scale
      handle.path = CGPath(
        roundedRect: CGRect(x: points[index].x - size / 2, y: points[index].y - size / 2, width: size, height: size),
        cornerWidth: size / 4, cornerHeight: size / 4, transform: nil)
    }
    applyColors()
  }

  /// Colors are resolved for the board's appearance.
  func applyColors() {
    for handle in handles {
      handle.fillColor = NSColor.paper.cgColor
      handle.strokeColor = NSColor.accentToken.cgColor
    }
    for dot in dots {
      let snapped = dot.value(forKey: "snapped") as? Bool ?? false
      dot.fillColor = (snapped ? NSColor.accentToken : NSColor.paper).cgColor
      dot.strokeColor = (snapped ? NSColor.accentToken : NSColor.canvasLine).cgColor
    }
    rubber.applyColors()
  }

  /// The line being drawn, in `style`; it grows out of the start point the first time (0.18 s).
  func showRubber(_ line: CanvasLinePath, style: CanvasLineStyle, grow: Bool) {
    rubber.isHidden = false
    rubber.isSelected = true
    rubber.shape(line, style)
    if grow {
      let animation = CABasicAnimation(keyPath: "strokeEnd")
      animation.fromValue = 0
      animation.toValue = 1
      animation.duration = 0.18
      rubber.add(animation, forKey: "grow")
    }
  }

  func hideRubber() {
    rubber.isHidden = true
    rubber.removeAllAnimations()
  }
}
