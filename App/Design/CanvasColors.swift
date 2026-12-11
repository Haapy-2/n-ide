import NovelCore

/// Names of the canvas palette (decision 39) for the 캔버스 menu and the board's right-click menu, in
/// `CanvasPalette.tokens` order. Fills are `CanvasObjectLayer.cardFill`.
enum CanvasColors {
  static func name(_ token: String) -> String {
    switch token {
    case "sand": "베이지"
    case "yellow": "노랑"
    case "green": "초록"
    case "teal": "청록"
    case "blue": "파랑"
    case "purple": "보라"
    case "pink": "분홍"
    default: "회색"
    }
  }

  /// The one color all picked colorable objects share, so the menu can check it; nil when they differ or none can be colored.
  static func shared(in canvas: CanvasFile, _ ids: Set<CanvasObjectID>) -> String? {
    let shown = Set(
      canvas.objects.filter { ids.contains($0.id) && CanvasFile.colorableKinds.contains($0.kind) }.map { CanvasPalette.shown($0.color) })
    return shown.count == 1 ? shown.first : nil
  }
}
