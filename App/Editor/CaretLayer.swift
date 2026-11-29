import AppKit
import QuartzCore

/// Draws a text view's caret(s) as Core Animation layers instead of in the view's own drawing.
/// Moving a caret only sets a layer position once; the in-between frames are filled by the render server,
/// so the main thread does no work while the caret glides and no text is redrawn under it.
/// Blinking is a layer animation too, restarted on every move so the caret stays solid while moving or typing.
@MainActor
final class CaretLayer {
  /// How long a move takes. DESIGN: animations stay under 150 ms.
  static let moveDuration: CFTimeInterval = 0.1

  var color: NSColor {
    didSet { applyColor() }
  }
  private let host = CaretHostView()
  private(set) var carets: [CALayer] = []
  private(set) var isShown = false
  /// Caret rects currently shown (view coords). Empty while hidden.
  private(set) var shownRects: [NSRect] = []

  /// A caret placed by the mouse jumps; only keyboard moves and typing glide. The redraw that shows the caret runs
  /// right after the event, so the app's current event is the click (or its drag/release).
  static func isMouse(_ event: NSEvent?) -> Bool {
    guard let event else { return false }
    return [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .otherMouseDown].contains(event.type)
  }

  init(in view: NSView, color: NSColor) {
    self.color = color
    host.frame = view.bounds
    host.autoresizingMask = [.width, .height]
    host.onAppearanceChange = { [weak self] in self?.applyColor() }
    view.addSubview(host)
    host.blinker.isHidden = true
  }

  /// Show carets at `rects` (the first is the leading caret). `animated` glides carets that were already shown from where they are now.
  func show(_ rects: [NSRect], animated: Bool) {
    guard rects != shownRects || !isShown else { return }
    let glide = animated && isShown && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    while carets.count < rects.count {
      let layer = CALayer()
      layer.anchorPoint = .zero
      layer.backgroundColor = resolvedColor
      host.blinker.addSublayer(layer)
      carets.append(layer)
    }
    while carets.count > rects.count { carets.removeLast().removeFromSuperlayer() }
    for (index, (layer, rect)) in zip(carets, rects).enumerated() {
      let old = index < shownRects.count ? shownRects[index] : nil
      layer.bounds = CGRect(origin: .zero, size: rect.size)
      if glide, let old, old.origin != rect.origin {
        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = NSValue(point: layer.presentation()?.position ?? old.origin)
        move.toValue = NSValue(point: rect.origin)
        move.duration = Self.moveDuration
        move.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(move, forKey: "move")
      } else {
        layer.removeAnimation(forKey: "move")
      }
      layer.position = rect.origin
    }
    host.blinker.isHidden = false
    restartBlink()
    CATransaction.commit()
    shownRects = rects
    isShown = true
  }

  func hide() {
    guard isShown else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    host.blinker.isHidden = true
    host.blinker.removeAllAnimations()
    for layer in carets { layer.removeAllAnimations() }
    CATransaction.commit()
    isShown = false
    shownRects = []
  }

  /// Same rhythm as the system caret: user defaults in ms, 0.5 s on and off when unset.
  private func restartBlink() {
    let defaults = UserDefaults.standard
    let on = max(defaults.double(forKey: "NSTextInsertionPointBlinkPeriodOn"), 0) / 1000
    let off = max(defaults.double(forKey: "NSTextInsertionPointBlinkPeriodOff"), 0) / 1000
    let onTime = on > 0 ? on : 0.5
    let offTime = off > 0 ? off : 0.5
    let blink = CAKeyframeAnimation(keyPath: "opacity")
    blink.values = [1, 0]
    blink.keyTimes = [0, NSNumber(value: onTime / (onTime + offTime)), 1]
    blink.calculationMode = .discrete
    blink.duration = onTime + offTime
    blink.repeatCount = .infinity
    host.blinker.add(blink, forKey: "blink")
  }

  /// CGColor is fixed at creation, so a dynamic color is resolved again for the view's light/dark appearance.
  private var resolvedColor: CGColor {
    var resolved = color.cgColor
    host.effectiveAppearance.performAsCurrentDrawingAppearance { resolved = color.cgColor }
    return resolved
  }

  private func applyColor() {
    let cgColor = resolvedColor
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for layer in carets { layer.backgroundColor = cgColor }
    CATransaction.commit()
  }
}

/// Layer-hosting view that owns the caret layers. Never takes clicks.
final class CaretHostView: NSView {
  let blinker = CALayer()
  var onAppearanceChange: () -> Void = {}

  override init(frame: NSRect) {
    super.init(frame: frame)
    let root = CALayer()
    // Sublayer coordinates match the flipped text view (y grows downward).
    root.isGeometryFlipped = true
    root.addSublayer(blinker)
    layer = root
    wantsLayer = true
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    onAppearanceChange()
  }
}
