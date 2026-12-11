import Foundation

/// How a connector is drawn (decision 70, 73): straight, elbow or curve, solid or dashed, with or without an arrowhead
/// at the end, and a width from `widths`. The file keeps only what differs from the default: `route`, `dashed: true`,
/// `arrow: false`, `lineWidth`.
public struct CanvasLineStyle: Equatable, Hashable, Sendable {
  /// Decision 73: DESIGN forbids lines of 3pt or more.
  public static let widths = [1.0, 1.5, 2.0, 2.5]
  public static let defaultWidth = 1.5

  public var dashed: Bool
  public var arrow: Bool
  /// nil = `defaultWidth`. A value outside `widths` from another app is drawn as is, kept between 0.5 and 2.5.
  public var width: Double?
  public var route: CanvasLineRoute

  public init(dashed: Bool = false, arrow: Bool = true, width: Double? = nil, route: CanvasLineRoute = .straight) {
    self.dashed = dashed
    self.arrow = arrow
    self.width = width
    self.route = route
  }

  public var drawnWidth: Double { min(max(width ?? Self.defaultWidth, 0.5), 2.5) }
}

extension CanvasFile {
  /// Restyle the connectors among `ids`; other kinds are left alone. nil width goes back to the default. Another route
  /// starts from its own unadjusted shape (21장 7번).
  public mutating func setLineStyle(of ids: Set<CanvasObjectID>, _ change: (inout CanvasLineStyle) -> Void) {
    for index in objects.indices where ids.contains(objects[index].id) && objects[index].kind == .connector {
      let route = objects[index].lineStyle.route
      change(&objects[index].lineStyle)
      if objects[index].lineStyle.width == CanvasLineStyle.defaultWidth { objects[index].lineStyle.width = nil }
      if objects[index].lineStyle.route != route {
        objects[index].bend = nil
        objects[index].extra["route"] = nil
      }
    }
  }
}
