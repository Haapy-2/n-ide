import Foundation

/// The four side midpoints a connector can be attached to (decision 70: "카드 네 면 가운데 점").
public enum CanvasSide: String, Codable, Sendable, CaseIterable {
  case top, right, bottom, left
}

extension CanvasObject {
  /// The unit step straight out of a side, rotation included.
  public func outward(_ side: CanvasSide) -> CanvasPoint {
    let center = frame.center
    let spot = sidePoint(side)
    let length = hypot(spot.x - center.x, spot.y - center.y)
    guard length > 0 else { return CanvasFile.axis(from: center, toward: spot) }
    return CanvasPoint(x: (spot.x - center.x) / length, y: (spot.y - center.y) / length)
  }

  /// Middle of one side, rotation included.
  public func sidePoint(_ side: CanvasSide) -> CanvasPoint {
    let center = frame.center
    let (localX, localY): (Double, Double) =
      switch side {
      case .top: (0, -frame.height / 2)
      case .right: (frame.width / 2, 0)
      case .bottom: (0, frame.height / 2)
      case .left: (-frame.width / 2, 0)
      }
    let radians = rotation * .pi / 180
    return CanvasPoint(
      x: center.x + localX * cos(radians) - localY * sin(radians),
      y: center.y + localX * sin(radians) + localY * cos(radians))
  }

  public func nearestSide(to point: CanvasPoint) -> CanvasSide {
    CanvasSide.allCases.min { a, b in
      let pa = sidePoint(a)
      let pb = sidePoint(b)
      return hypot(pa.x - point.x, pa.y - point.y) < hypot(pb.x - point.x, pb.y - point.y)
    } ?? .right
  }
}

extension CanvasFile {
  /// How far outside an object a connector still snaps to it (undecided 75: start at 24pt, tune after a hand check).
  public static let snapDistance = 24.0

  /// The card or text box a connector being drawn would attach to at `point`: the topmost one the point is on or within
  /// `snap` of, and its side nearest the point. Connectors and `excluding` are skipped.
  public func attachTarget(
    near point: CanvasPoint, excluding: CanvasObjectID? = nil, snap: Double = snapDistance
  ) -> (id: CanvasObjectID, side: CanvasSide)? {
    for object in objects.reversed() where object.kind != .connector && object.id != excluding {
      guard object.frame.insetBy(snap).containsRotated(point, degrees: object.rotation) else { continue }
      return (object.id, object.nearestSide(to: point))
    }
    return nil
  }

  /// Connect two sides. The same two objects connected again keep their one line and only move its sides (21장 6번).
  @discardableResult
  public mutating func connect(
    _ from: CanvasObjectID, side fromSide: CanvasSide, to: CanvasObjectID, side toSide: CanvasSide,
    style: CanvasLineStyle = CanvasLineStyle()
  ) -> CanvasObjectID? {
    guard from != to, object(from)?.kind != .connector, object(to)?.kind != .connector,
      object(from) != nil, object(to) != nil
    else { return nil }
    if let index = objects.firstIndex(where: { $0.kind == .connector && $0.start == .object(from) && $0.end == .object(to) }) {
      objects[index].startSide = fromSide
      objects[index].endSide = toSide
      return objects[index].id
    }
    if let index = objects.firstIndex(where: { $0.kind == .connector && $0.start == .object(to) && $0.end == .object(from) }) {
      objects[index].startSide = toSide
      objects[index].endSide = fromSide
      return objects[index].id
    }
    var connector = CanvasObject(kind: .connector, start: .object(from), end: .object(to), lineStyle: style)
    connector.startSide = fromSide
    connector.endSide = toSide
    objects.append(connector)
    return connector.id
  }
}
