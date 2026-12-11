import Foundation

public struct CanvasPoint: Codable, Equatable, Sendable {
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
  /// Where a connector is drawn: an end pinned to a side sits on that side's midpoint; another attached end sits on the
  /// edge of its object, on the straight line toward the other end (rotation included), so lines meet card edges instead
  /// of disappearing under them. nil when an end's object is gone.
  public func endpoints(of connector: CanvasObject) -> (start: CanvasPoint, end: CanvasPoint)? {
    endpoints(of: connector, lookup: object)
  }

  /// Same, finding objects through `lookup` (an `ObjectIndex` when many lines are drawn at once).
  public func endpoints(
    of connector: CanvasObject, lookup: (CanvasObjectID) -> CanvasObject?
  ) -> (start: CanvasPoint, end: CanvasPoint)? {
    guard let start = connector.start, let end = connector.end,
      let startAnchor = sided(start, connector.startSide, lookup: lookup) ?? anchor(start, lookup: lookup),
      let endAnchor = sided(end, connector.endSide, lookup: lookup) ?? anchor(end, lookup: lookup)
    else { return nil }
    return (
      sided(start, connector.startSide, lookup: lookup) ?? edgePoint(start, toward: endAnchor, lookup: lookup)
        ?? startAnchor,
      sided(end, connector.endSide, lookup: lookup) ?? edgePoint(end, toward: startAnchor, lookup: lookup) ?? endAnchor
    )
  }

  /// The side midpoint an end is pinned to, when it has a side and sits on a card or text box.
  private func sided(
    _ end: CanvasEnd, _ side: CanvasSide?, lookup: (CanvasObjectID) -> CanvasObject?
  ) -> CanvasPoint? {
    guard let side, case .object(let id) = end, let object = lookup(id), object.kind != .connector else { return nil }
    return object.sidePoint(side)
  }

  /// The middle of an end: an object's center, a free point, or the midpoint of a connector it's attached to.
  /// `visiting` stops connectors that point at each other (only a hand-edited file can have that) from looping.
  private func anchor(
    _ end: CanvasEnd, lookup: (CanvasObjectID) -> CanvasObject?, visiting: Set<CanvasObjectID> = []
  ) -> CanvasPoint? {
    switch end {
    case .point(let x, let y):
      return CanvasPoint(x: x, y: y)
    case .object(let id):
      guard let object = lookup(id) else { return nil }
      guard object.kind == .connector else { return object.frame.center }
      guard !visiting.contains(id), let start = object.start, let end = object.end else { return nil }
      let visiting = visiting.union([id])
      guard let a = anchor(start, lookup: lookup, visiting: visiting),
        let b = anchor(end, lookup: lookup, visiting: visiting) else { return nil }
      return CanvasPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
  }

  private func edgePoint(
    _ end: CanvasEnd, toward target: CanvasPoint, lookup: (CanvasObjectID) -> CanvasObject?
  ) -> CanvasPoint? {
    guard case .object(let id) = end, let object = lookup(id), object.kind != .connector else { return nil }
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
