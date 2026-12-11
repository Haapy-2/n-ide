import Foundation

/// Which part of the endless canvas is on screen (PLAN ch.20 #4): view point = origin + canvas point × scale.
/// Scale stays within 10~400% and the origin within the coordinate range, so the paper can't be lost (C9).
public struct CanvasViewport: Equatable, Sendable {
  public static let scaleRange = 0.1...4.0
  /// Steps of the zoom menu commands.
  public static let steps = [0.1, 0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4]

  public private(set) var originX: Double
  public private(set) var originY: Double
  public private(set) var scale: Double

  public init(originX: Double = 0, originY: Double = 0, scale: Double = 1) {
    self.originX = 0
    self.originY = 0
    self.scale = 1
    set(originX: originX, originY: originY, scale: scale)
  }

  public mutating func set(originX: Double, originY: Double, scale: Double? = nil) {
    if let scale, scale.isFinite { self.scale = min(max(scale, Self.scaleRange.lowerBound), Self.scaleRange.upperBound) }
    let limit = CanvasFile.coordinateLimit * self.scale
    if originX.isFinite { self.originX = min(max(originX, -limit), limit) }
    if originY.isFinite { self.originY = min(max(originY, -limit), limit) }
  }

  public func viewPoint(_ point: CanvasPoint) -> CanvasPoint {
    CanvasPoint(x: originX + point.x * scale, y: originY + point.y * scale)
  }

  public func canvasPoint(_ view: CanvasPoint) -> CanvasPoint {
    CanvasPoint(x: (view.x - originX) / scale, y: (view.y - originY) / scale)
  }

  /// The canvas area a view of this size shows.
  public func visibleRect(width: Double, height: Double) -> CanvasRect {
    let topLeft = canvasPoint(CanvasPoint(x: 0, y: 0))
    return CanvasRect(x: topLeft.x, y: topLeft.y, width: width / scale, height: height / scale)
  }

  public mutating func pan(dx: Double, dy: Double) {
    set(originX: originX + dx, originY: originY + dy)
  }

  /// Zoom keeping the canvas point under `anchor` (a view point) where it is.
  public mutating func zoom(to newScale: Double, around anchor: CanvasPoint) {
    let fixed = canvasPoint(anchor)
    let clamped = min(max(newScale, Self.scaleRange.lowerBound), Self.scaleRange.upperBound)
    set(originX: anchor.x - fixed.x * clamped, originY: anchor.y - fixed.y * clamped, scale: clamped)
  }

  /// The next menu step up or down from the current scale.
  public func steppedScale(up: Bool) -> Double {
    if up { return Self.steps.first { $0 > scale + 0.001 } ?? Self.steps.last! }
    return Self.steps.last { $0 < scale - 0.001 } ?? Self.steps.first!
  }

  /// Show all of `rect` in a view of this size with a margin, never enlarged past 100%. An empty canvas shows 100% at the margin.
  public static func fitting(_ rect: CanvasRect?, width: Double, height: Double, margin: Double) -> CanvasViewport {
    guard let rect, width > margin * 2, height > margin * 2 else {
      return CanvasViewport(originX: margin, originY: margin)
    }
    let scale = min(
      (width - margin * 2) / max(rect.width, 1), (height - margin * 2) / max(rect.height, 1), 1)
    let clamped = min(max(scale, scaleRange.lowerBound), scaleRange.upperBound)
    return CanvasViewport(
      originX: (width - rect.width * clamped) / 2 - rect.x * clamped,
      originY: (height - rect.height * clamped) / 2 - rect.y * clamped, scale: clamped)
  }
}

extension CanvasRect {
  public func intersects(_ other: CanvasRect) -> Bool {
    x < other.x + other.width && other.x < x + width && y < other.y + other.height && other.y < y + height
  }

  public func contains(_ point: CanvasPoint) -> Bool {
    point.x >= x && point.x <= x + width && point.y >= y && point.y <= y + height
  }

  /// This rect grown by `amount` on every side.
  public func insetBy(_ amount: Double) -> CanvasRect {
    CanvasRect(x: x - amount, y: y - amount, width: width + amount * 2, height: height + amount * 2)
  }
}

extension CanvasFile {
  /// The box around every card, text box and line end; nil for an empty canvas.
  public var contentBounds: CanvasRect? {
    var minX = Double.infinity
    var minY = Double.infinity
    var maxX = -Double.infinity
    var maxY = -Double.infinity
    let index = ObjectIndex(self)
    for object in objects {
      if object.kind == .connector {
        guard let ends = endpoints(of: object, lookup: index.object) else { continue }
        for point in [ends.start, ends.end] {
          minX = min(minX, point.x)
          minY = min(minY, point.y)
          maxX = max(maxX, point.x)
          maxY = max(maxY, point.y)
        }
      } else {
        minX = min(minX, object.frame.x)
        minY = min(minY, object.frame.y)
        maxX = max(maxX, object.frame.x + object.frame.width)
        maxY = max(maxY, object.frame.y + object.frame.height)
      }
    }
    guard minX.isFinite, minY.isFinite else { return nil }
    return CanvasRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
  }

  /// The front-most object under a canvas point: a card or text box by its frame (rotation included), a line within
  /// `tolerance` canvas points of it.
  public func hit(_ point: CanvasPoint, tolerance: Double) -> CanvasObjectID? {
    let index = ObjectIndex(self)
    for object in objects.reversed() {
      if object.kind == .connector {
        guard let ends = endpoints(of: object, lookup: index.object) else { continue }
        if Self.distance(from: point, toSegment: ends.start, ends.end) <= tolerance { return object.id }
      } else if object.frame.containsRotated(point, degrees: object.rotation) {
        return object.id
      }
    }
    return nil
  }

  static func distance(from p: CanvasPoint, toSegment a: CanvasPoint, _ b: CanvasPoint) -> Double {
    let dx = b.x - a.x
    let dy = b.y - a.y
    let length = dx * dx + dy * dy
    let t = length == 0 ? 0 : min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / length, 0), 1)
    return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
  }
}

extension CanvasRect {
  public func containsRotated(_ point: CanvasPoint, degrees: Double) -> Bool {
    guard degrees != 0 else { return contains(point) }
    let c = center
    let radians = -degrees * .pi / 180
    let dx = point.x - c.x
    let dy = point.y - c.y
    let local = CanvasPoint(x: c.x + dx * cos(radians) - dy * sin(radians), y: c.y + dx * sin(radians) + dy * cos(radians))
    return contains(local)
  }
}

/// Objects by ID, so drawing every line doesn't search the whole list for each end.
public struct ObjectIndex: Sendable {
  private var byID: [CanvasObjectID: CanvasObject]

  public init(_ canvas: CanvasFile) {
    byID = Dictionary(canvas.objects.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  }

  public func object(_ id: CanvasObjectID) -> CanvasObject? { byID[id] }

  public mutating func replace(_ object: CanvasObject) { byID[object.id] = object }
}
