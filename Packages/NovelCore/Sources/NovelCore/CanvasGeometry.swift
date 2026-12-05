import Foundation

public struct CanvasPoint: Equatable, Sendable {
  public var x: Double
  public var y: Double

  public init(x: Double, y: Double) {
    self.x = x
    self.y = y
  }
}

extension CanvasRect {
  public var center: CanvasPoint { CanvasPoint(x: x + width / 2, y: y + height / 2) }
}

extension CanvasFile {
  /// Where a connector is drawn: an attached end sits on the edge of its object, on the straight line toward the other end
  /// (rotation included), so lines meet card edges instead of disappearing under them. nil when an end's object is gone.
  public func endpoints(of connector: CanvasObject) -> (start: CanvasPoint, end: CanvasPoint)? {
    guard let start = connector.start, let end = connector.end,
      let startAnchor = anchor(start), let endAnchor = anchor(end)
    else { return nil }
    return (edgePoint(start, toward: endAnchor) ?? startAnchor, edgePoint(end, toward: startAnchor) ?? endAnchor)
  }

  /// The middle of an end: an object's center, a free point, or the midpoint of a connector it's attached to
  /// (one level only, so connectors pointing at each other can't loop).
  private func anchor(_ end: CanvasEnd, depth: Int = 0) -> CanvasPoint? {
    switch end {
    case .point(let x, let y):
      return CanvasPoint(x: x, y: y)
    case .object(let id):
      guard let object = object(id) else { return nil }
      guard object.kind == .connector else { return object.frame.center }
      guard depth == 0, let start = object.start, let end = object.end,
        let a = anchor(start, depth: depth + 1), let b = anchor(end, depth: depth + 1)
      else { return nil }
      return CanvasPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
  }

  private func edgePoint(_ end: CanvasEnd, toward target: CanvasPoint) -> CanvasPoint? {
    guard case .object(let id) = end, let object = object(id), object.kind != .connector else { return nil }
    let center = object.frame.center
    let radians = object.rotation * .pi / 180
    // Into the object's own unrotated space, clip to its half size, and back.
    let dx = target.x - center.x
    let dy = target.y - center.y
    let localX = dx * cos(-radians) - dy * sin(-radians)
    let localY = dx * sin(-radians) + dy * cos(-radians)
    let halfWidth = object.frame.width / 2
    let halfHeight = object.frame.height / 2
    guard localX != 0 || localY != 0, halfWidth > 0 || halfHeight > 0 else { return center }
    let scale = min(
      localX == 0 ? .infinity : halfWidth / abs(localX), localY == 0 ? .infinity : halfHeight / abs(localY), 1)
    let edgeX = localX * scale
    let edgeY = localY * scale
    return CanvasPoint(
      x: center.x + edgeX * cos(radians) - edgeY * sin(radians),
      y: center.y + edgeX * sin(radians) + edgeY * cos(radians))
  }
}
