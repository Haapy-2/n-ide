import Foundation

/// Low-saturation palette for canvas objects (decision 39). Files store the token name; the app maps it to a color with a
/// light and a dark value. Gray is the default and is stored as nil, so a card left gray writes no `color` at all.
public enum CanvasPalette {
  public static let gray = "gray"
  /// Menu order.
  public static let tokens = [gray, "sand", "yellow", "green", "teal", "blue", "purple", "pink"]

  /// The token a color value shows as: unknown tokens and `#RRGGBB` values not handled yet show gray (F2), while the
  /// file keeps the value.
  public static func shown(_ color: String?) -> String {
    guard let color, tokens.contains(color) else { return gray }
    return color
  }
}

extension CanvasFile {
  /// Kinds a color shows on. Text boxes and connectors get theirs with text and line styles.
  public static let colorableKinds: Set<CanvasObject.Kind> = [.card]

  /// Color the objects that can show one; gray clears the value.
  public mutating func setColor(_ token: String, of ids: Set<CanvasObjectID>) {
    let value = token == CanvasPalette.gray ? nil : token
    for index in objects.indices
    where ids.contains(objects[index].id) && Self.colorableKinds.contains(objects[index].kind) {
      objects[index].color = value
    }
  }
}
