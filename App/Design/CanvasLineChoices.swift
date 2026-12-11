import NovelCore

/// What the line menus (캔버스 > 선, right-click on a line) show for the picked connectors: a check when all of them share
/// the value, and what a toggle sets (dashed when any is solid, solid when all are dashed).
struct CanvasLineChoices {
  let dashed: Bool
  let arrow: Bool
  /// nil when the picked lines differ.
  let width: Double?
  /// nil when the picked lines differ.
  let route: CanvasLineRoute?
  /// Some picked line has been reshaped by its handles, so `모양 되돌리기` has something to do.
  let adjusted: Bool

  init?(_ canvas: CanvasFile, _ ids: Set<CanvasObjectID>) {
    let styles = canvas.objects.filter { ids.contains($0.id) && $0.kind == .connector }.map(\.lineStyle)
    guard !styles.isEmpty else { return nil }
    dashed = styles.allSatisfy(\.dashed)
    arrow = styles.allSatisfy(\.arrow)
    let widths = Set(styles.map(\.drawnWidth))
    width = widths.count == 1 ? widths.first : nil
    let routes = Set(styles.map(\.route))
    route = routes.count == 1 ? routes.first : nil
    adjusted = canvas.objects.contains { ids.contains($0.id) && $0.kind == .connector && $0.bend != nil }
  }

  static let routes: [(CanvasLineRoute, String)] = [(.straight, "직선"), (.elbow, "꺾은선"), (.curve, "곡선")]

  static func widthName(_ width: Double) -> String {
    width == width.rounded() ? "\(Int(width))pt" : "\(width)pt"
  }
}
