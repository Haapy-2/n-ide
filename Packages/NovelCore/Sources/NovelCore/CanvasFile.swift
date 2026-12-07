import Foundation

/// Contents of `plot/<ID>.canvas.json` (PLAN ch.20 #2): one plot's canvas. Array order of `objects` is back-to-front order.
/// Its version is separate from `project.json`'s, so the canvas format can grow without touching the project format.
public struct CanvasFile: Codable, Equatable, Sendable {
  public static let currentSchemaVersion = 1
  /// Coordinates past this are pulled back on reading (C9): a stray value must not make "show all" zoom out to nothing.
  public static let coordinateLimit = 1_000_000.0
  public static let sizeLimit = 100_000.0

  public var schemaVersion: Int
  /// Plot title at the last save, so a canvas whose tree entry is lost can be named again (L5).
  public var title: String
  public var objects: [CanvasObject]

  public init(title: String = "", objects: [CanvasObject] = []) {
    schemaVersion = Self.currentSchemaVersion
    self.title = title
    self.objects = objects
  }

  private enum CodingKeys: String, CodingKey { case schemaVersion, title, objects }

  /// One object that can't be read is dropped, not the whole canvas (C3); `repaired()` reports it.
  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
    title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
    let lenient = try container.decodeIfPresent([Lenient].self, forKey: .objects) ?? []
    objects = lenient.compactMap(\.object)
    droppedOnRead = lenient.count - objects.count
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(schemaVersion, forKey: .schemaVersion)
    try container.encode(title, forKey: .title)
    try container.encode(objects, forKey: .objects)
  }

  /// The bytes written to `.canvas.json` and to canvas snapshots: fixed key order for clean diffs, not indented since a large
  /// canvas is written often.
  public func diskData() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(self)
  }

  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.schemaVersion == rhs.schemaVersion && lhs.title == rhs.title && lhs.objects == rhs.objects
  }

  private var droppedOnRead = 0

  private struct Lenient: Decodable {
    let object: CanvasObject?
    init(from decoder: Decoder) throws { object = try? CanvasObject(from: decoder) }
  }

  /// Fixes what can be fixed item by item (C3, C9): unreadable objects are already gone, a repeated ID keeps its first object,
  /// coordinates and sizes are pulled into range, and a connector whose end points at a missing object is dropped.
  /// `changed` says whether anything was fixed, so the app can say so.
  public func repaired() -> (canvas: CanvasFile, changed: Bool) {
    var changed = droppedOnRead > 0
    var seen = Set<CanvasObjectID>()
    var objects: [CanvasObject] = []
    for var object in self.objects {
      guard seen.insert(object.id).inserted else {
        changed = true
        continue
      }
      let fixed = object.frame.clamped()
      if fixed != object.frame {
        object.frame = fixed
        changed = true
      }
      for keyPath in [\CanvasObject.start, \CanvasObject.end] {
        let end = object[keyPath: keyPath]
        let clamped = end?.clamped()
        if clamped != end {
          object[keyPath: keyPath] = clamped
          changed = true
        }
      }
      objects.append(object)
    }
    // A connector hanging from a dropped connector goes too, until nothing more drops.
    var dropping = true
    while dropping {
      let ids = Set(objects.map(\.id))
      let count = objects.count
      objects.removeAll { object in
        [object.start, object.end].contains { end in
          guard case .object(let id) = end else { return false }
          return !ids.contains(id) || id == object.id
        }
      }
      dropping = objects.count != count
      changed = changed || dropping
    }
    var canvas = self
    canvas.objects = objects
    canvas.droppedOnRead = 0
    return (canvas, changed)
  }
}

/// Unique ID of one canvas object. Lowercase UUID like the other IDs.
public struct CanvasObjectID: Hashable, Codable, Sendable, CustomStringConvertible {
  public let rawValue: String
  public init(rawValue: String) { self.rawValue = rawValue }
  public static func make() -> CanvasObjectID { CanvasObjectID(rawValue: UUID().uuidString.lowercased()) }
  public var description: String { rawValue }

  public init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    let raw = try container.decode(String.self)
    guard !raw.isEmpty else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "빈 물체 ID") }
    rawValue = raw
  }
  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

/// Position and size in canvas points (Double, origin top-left, y down).
public struct CanvasRect: Codable, Equatable, Sendable {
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

  public func clamped() -> CanvasRect {
    let limit = CanvasFile.coordinateLimit
    let size = CanvasFile.sizeLimit
    return CanvasRect(
      x: min(max(x, -limit), limit), y: min(max(y, -limit), limit),
      width: min(max(width, 0), size), height: min(max(height, 0), size))
  }
}

/// Where a connector end is: attached to an object (it follows that object), or a free point.
public enum CanvasEnd: Codable, Equatable, Sendable {
  case object(CanvasObjectID)
  case point(x: Double, y: Double)

  private enum CodingKeys: String, CodingKey { case object, x, y }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    if let id = try container.decodeIfPresent(CanvasObjectID.self, forKey: .object) {
      self = .object(id)
    } else {
      self = .point(x: try container.decode(Double.self, forKey: .x), y: try container.decode(Double.self, forKey: .y))
    }
  }

  func clamped() -> CanvasEnd {
    guard case .point(let x, let y) = self else { return self }
    let limit = CanvasFile.coordinateLimit
    return .point(x: min(max(x, -limit), limit), y: min(max(y, -limit), limit))
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .object(let id): try container.encode(id, forKey: .object)
    case .point(let x, let y):
      try container.encode(x, forKey: .x)
      try container.encode(y, forKey: .y)
    }
  }
}
