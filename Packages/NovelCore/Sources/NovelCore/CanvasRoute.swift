import Foundation

/// The line shapes of decision 70. A straight line has no handle; a curve passes through its one handle; an elbow's
/// middle run slides along one axis by its two corners or its middle.
public enum CanvasLineRoute: String, CaseIterable, Sendable {
  case straight, elbow, curve
}

/// A connector as drawn: the corners of straight runs, or cubic curve pieces joined end to end (start, then two control
/// points and an end for each piece).
public enum CanvasLinePath: Equatable, Sendable {
  case polyline([CanvasPoint])
  case curve([CanvasPoint])

  public var start: CanvasPoint {
    switch self {
    case .polyline(let points), .curve(let points): points[0]
    }
  }

  public var end: CanvasPoint {
    switch self {
    case .polyline(let points), .curve(let points): points[points.count - 1]
    }
  }

  /// Unit direction the line arrives in at its end, for the arrowhead. Zero-length tails are skipped.
  public var arrival: CanvasPoint {
    let end = self.end
    let points: [CanvasPoint]
    switch self {
    case .polyline(let all), .curve(let all): points = all
    }
    for point in points.dropLast().reversed() {
      let length = hypot(end.x - point.x, end.y - point.y)
      if length > 0.001 { return CanvasPoint(x: (end.x - point.x) / length, y: (end.y - point.y) / length) }
    }
    return CanvasPoint(x: 1, y: 0)
  }

  /// Points along the line, close enough together for hit testing and bounds.
  public var samples: [CanvasPoint] {
    switch self {
    case .polyline(let points):
      return points
    case .curve(let points):
      let steps = 24 * (points.count - 1) / 3
      return (0...steps).map { point(at: Double($0) / Double(steps)) }
    }
  }

  /// A point at `t` in 0...1: along runs and curve pieces, each piece taking an equal share of `t`.
  func point(at t: Double) -> CanvasPoint {
    switch self {
    case .polyline(let points):
      let scaled = t * Double(points.count - 1)
      let index = min(Int(scaled), points.count - 2)
      let local = scaled - Double(index)
      return CanvasPoint(
        x: points[index].x + (points[index + 1].x - points[index].x) * local,
        y: points[index].y + (points[index + 1].y - points[index].y) * local)
    case .curve(let points):
      let pieces = (points.count - 1) / 3
      let scaled = t * Double(pieces)
      let piece = min(Int(scaled), pieces - 1)
      let t = scaled - Double(piece)
      let (p0, p1, p2, p3) = (points[piece * 3], points[piece * 3 + 1], points[piece * 3 + 2], points[piece * 3 + 3])
      let u = 1 - t
      let a = u * u * u
      let b = 3 * u * u * t
      let c = 3 * u * t * t
      let d = t * t * t
      return CanvasPoint(x: a * p0.x + b * p1.x + c * p2.x + d * p3.x, y: a * p0.y + b * p1.y + c * p2.y + d * p3.y)
    }
  }

  public var bounds: CanvasRect {
    let points = samples
    let xs = points.map(\.x)
    let ys = points.map(\.y)
    return CanvasRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
  }

  public func distance(to point: CanvasPoint) -> Double {
    let points = samples
    guard points.count > 1 else { return hypot(point.x - points[0].x, point.y - points[0].y) }
    return zip(points, points.dropFirst()).map { CanvasFile.distance(from: point, toSegment: $0, $1) }.min()!
  }
}

extension CanvasFile {
  /// The drawn shape of a connector, or nil when an end's object is gone.
  public func path(of connector: CanvasObject) -> CanvasLinePath? { path(of: connector, lookup: object) }

  public func path(of connector: CanvasObject, lookup: (CanvasObjectID) -> CanvasObject?) -> CanvasLinePath? {
    guard let ends = endpoints(of: connector, lookup: lookup), let start = connector.start, let end = connector.end
    else { return nil }
    return Self.path(
      from: ends.start, outward: outward(start, connector.startSide, at: ends.start, other: ends.end, lookup: lookup),
      to: ends.end, outward: outward(end, connector.endSide, at: ends.end, other: ends.start, lookup: lookup),
      route: connector.lineStyle.route, bend: connector.bend)
  }

  /// Where a line's handles are drawn: none on a straight line or a one-corner elbow, the middle of a curve, an elbow's
  /// two corners and the middle between them.
  public func handles(of connector: CanvasObject, lookup: (CanvasObjectID) -> CanvasObject?) -> [CanvasPoint] {
    switch path(of: connector, lookup: lookup) {
    case .polyline(let points) where points.count == 4 && connector.lineStyle.route == .elbow:
      return [points[1], CanvasPoint(x: (points[1].x + points[2].x) / 2, y: (points[1].y + points[2].y) / 2), points[2]]
    case .some(let path) where connector.lineStyle.route == .curve:
      return [path.point(at: 0.5)]
    default:
      return []
    }
  }

  /// Drag a connector's handle to `point`: a curve then passes through it, an elbow's middle run moves to it along its
  /// one free axis. A bend this close to none is dropped, so a small wobble doesn't leave an adjusted shape behind.
  public mutating func bend(_ id: CanvasObjectID, through point: CanvasPoint) {
    guard let index = objects.firstIndex(where: { $0.id == id }), objects[index].kind == .connector else { return }
    var plain = objects[index]
    plain.bend = nil
    var bend: CanvasPoint?
    switch (plain.lineStyle.route, path(of: plain)) {
    case (.curve, .some(let path)):
      let middle = path.point(at: 0.5)
      bend = CanvasPoint(x: point.x - middle.x, y: point.y - middle.y)
    case (.elbow, .polyline(let points)) where points.count == 4:
      // The axis comes from how the line leaves, as in `path`: with both ends lined up the middle run has no length,
      // so its corners can't tell which way it slides.
      guard let ends = endpoints(of: plain, lookup: object), let start = plain.start else { return }
      let out = outward(start, plain.startSide, at: ends.start, other: ends.end, lookup: object)
      bend =
        abs(out.x) >= abs(out.y)
        ? CanvasPoint(x: point.x - points[1].x, y: 0) : CanvasPoint(x: 0, y: point.y - points[1].y)
    default:
      return
    }
    if let value = bend, hypot(value.x, value.y) < 0.5 { bend = nil }
    objects[index].bend = bend
  }

  /// `모양 되돌리기`: lines among `ids` go back to the shape they fall into by themselves.
  public mutating func resetShape(of ids: Set<CanvasObjectID>) {
    for index in objects.indices where ids.contains(objects[index].id) && objects[index].kind == .connector {
      objects[index].bend = nil
    }
  }

  /// The way out of an end: a side's own direction (rotation included), otherwise the main axis toward the other end.
  private func outward(
    _ end: CanvasEnd, _ side: CanvasSide?, at point: CanvasPoint, other: CanvasPoint,
    lookup: (CanvasObjectID) -> CanvasObject?
  ) -> CanvasPoint {
    if let side, case .object(let id) = end, let object = lookup(id), object.kind != .connector {
      return object.outward(side)
    }
    return Self.axis(from: point, toward: other)
  }

  /// The main axis from one point toward another, as a unit step.
  public static func axis(from point: CanvasPoint, toward other: CanvasPoint) -> CanvasPoint {
    let dx = other.x - point.x
    let dy = other.y - point.y
    return abs(dx) >= abs(dy) ? CanvasPoint(x: dx < 0 ? -1 : 1, y: 0) : CanvasPoint(x: 0, y: dy < 0 ? -1 : 1)
  }

  /// The shape between two points leaving and arriving along `out` and `into` (unit steps pointing away from each
  /// end), also used for the line that follows the pointer while connecting.
  public static func path(
    from start: CanvasPoint, outward out: CanvasPoint, to end: CanvasPoint, outward into: CanvasPoint,
    route: CanvasLineRoute, bend: CanvasPoint?
  ) -> CanvasLinePath {
    let bend = bend ?? CanvasPoint(x: 0, y: 0)
    switch route {
    case .straight:
      return .polyline([start, end])
    case .curve:
      // Leaving and arriving along the sides' directions, as in the mockup. A bent curve is two pieces meeting at the
      // dragged point, so it passes through it and still leaves and arrives straight out of the sides.
      let reach = max(24, 0.4 * hypot(end.x - start.x, end.y - start.y))
      let first = CanvasPoint(x: start.x + out.x * reach, y: start.y + out.y * reach)
      let last = CanvasPoint(x: end.x + into.x * reach, y: end.y + into.y * reach)
      guard bend.x != 0 || bend.y != 0 else { return .curve([start, first, last, end]) }
      let plain = CanvasLinePath.curve([start, first, last, end]).point(at: 0.5)
      let middle = CanvasPoint(x: plain.x + bend.x, y: plain.y + bend.y)
      let chord = hypot(end.x - start.x, end.y - start.y)
      let way = chord > 0 ? CanvasPoint(x: (end.x - start.x) / chord, y: (end.y - start.y) / chord) : out
      let toMiddle = max(24, 0.4 * hypot(middle.x - start.x, middle.y - start.y))
      let fromMiddle = max(24, 0.4 * hypot(end.x - middle.x, end.y - middle.y))
      return .curve([
        start, CanvasPoint(x: start.x + out.x * toMiddle, y: start.y + out.y * toMiddle),
        CanvasPoint(x: middle.x - way.x * toMiddle, y: middle.y - way.y * toMiddle), middle,
        CanvasPoint(x: middle.x + way.x * fromMiddle, y: middle.y + way.y * fromMiddle),
        CanvasPoint(x: end.x + into.x * fromMiddle, y: end.y + into.y * fromMiddle), end,
      ])
    case .elbow:
      let leavesSideways = abs(out.x) >= abs(out.y)
      let arrivesSideways = abs(into.x) >= abs(into.y)
      switch (leavesSideways, arrivesSideways) {
      case (true, true):
        let x = (start.x + end.x) / 2 + bend.x
        return .polyline([start, CanvasPoint(x: x, y: start.y), CanvasPoint(x: x, y: end.y), end])
      case (false, false):
        let y = (start.y + end.y) / 2 + bend.y
        return .polyline([start, CanvasPoint(x: start.x, y: y), CanvasPoint(x: end.x, y: y), end])
      case (true, false):
        return .polyline([start, CanvasPoint(x: end.x, y: start.y), end])
      case (false, true):
        return .polyline([start, CanvasPoint(x: start.x, y: end.y), end])
      }
    }
  }
}
