import Foundation

/// Crop and quarter-turn rotation of a picture (PLAN ch.19, decision 56). Only the arithmetic: the app draws and encodes.
/// The crop box is in fractions (0…1) of the picture as it looks after rotating, so it stays put across preview and full sizes.
public struct ImageEdit: Equatable, Sendable {
  /// A rectangle with its origin at the top-left. NovelCore has no CoreGraphics (Foundation only), so it keeps its own.
  public struct Box: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
      self.x = x
      self.y = y
      self.width = width
      self.height = height
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
  }

  public struct Size: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
      self.width = width
      self.height = height
    }
  }

  /// Clockwise quarter turns, 0…3
  public private(set) var quarterTurns = 0
  /// Visible part, in fractions of the rotated picture
  public private(set) var crop = Box(x: 0, y: 0, width: 1, height: 1)

  /// Smallest crop side, as a fraction. Keeps the handles from crossing and the result from vanishing.
  public static let minimumSide = 0.05

  public init() {}

  public var isIdentity: Bool { self == ImageEdit() }

  /// Turn a quarter. The crop box turns with the picture, so the same part stays chosen.
  public mutating func rotate(clockwise: Bool) {
    let box = crop
    if clockwise {
      quarterTurns = (quarterTurns + 1) % 4
      crop = Box(x: 1 - box.maxY, y: box.x, width: box.height, height: box.width)
    } else {
      quarterTurns = (quarterTurns + 3) % 4
      crop = Box(x: box.y, y: 1 - box.maxX, width: box.height, height: box.width)
    }
  }

  /// Set the crop box, kept inside the picture and at least `minimumSide` on each side.
  public mutating func setCrop(_ box: Box) {
    let side = Self.minimumSide
    let width = min(max(box.width, side), 1)
    let height = min(max(box.height, side), 1)
    crop = Box(x: min(max(box.x, 0), 1 - width), y: min(max(box.y, 0), 1 - height), width: width, height: height)
  }

  /// Size after rotating a picture of `size`.
  public func rotatedSize(_ size: Size) -> Size {
    quarterTurns % 2 == 0 ? size : Size(width: size.height, height: size.width)
  }

  /// Crop in whole pixels of the rotated picture (origin top-left), at least 1×1 and inside it.
  public func pixelCrop(in rotated: Size) -> Box {
    let minX = (crop.x * rotated.width).rounded()
    let minY = (crop.y * rotated.height).rounded()
    let maxX = (crop.maxX * rotated.width).rounded()
    let maxY = (crop.maxY * rotated.height).rounded()
    let x = min(max(minX, 0), max(rotated.width - 1, 0))
    let y = min(max(minY, 0), max(rotated.height - 1, 0))
    return Box(x: x, y: y, width: max(min(maxX, rotated.width) - x, 1), height: max(min(maxY, rotated.height) - y, 1))
  }

  /// Name the edited copy gets: `지도 (편집)`. Editing an edited copy doesn't stack the mark.
  public static func editedName(_ name: String) -> String {
    let mark = " (편집)"
    return name.hasSuffix(mark) ? name : name + mark
  }
}
