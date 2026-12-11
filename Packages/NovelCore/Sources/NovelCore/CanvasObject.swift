import Foundation

/// One thing on a canvas: card, text box, connector, and later shapes, pictures (PLAN ch.20 #4).
/// Fields this app doesn't know (written by a newer iPad app) are kept in `extra` and written back unchanged (F2).
public struct CanvasObject: Codable, Equatable, Sendable, Identifiable {
  public let id: CanvasObjectID
  public var kind: Kind
  /// Unused by connectors, whose shape comes from `start` and `end`; not written for them.
  public var frame: CanvasRect
  /// Degrees, clockwise.
  public var rotation: Double
  public var text: String
  /// Palette token name (`Colors.xcassets`) or `#RRGGBB` (decision 39). nil = the kind's default.
  public var color: String?
  /// Objects with the same value move together.
  public var group: String?
  /// Links stored at the start only (decision 40); numbers and titles are read when shown.
  public var episodes: [EpisodeID]
  public var lore: [DocumentID]
  /// Connector ends. nil for other kinds.
  public var start: CanvasEnd?
  public var end: CanvasEnd?
  /// Connectors only; default for other kinds and not written for them.
  public var lineStyle: CanvasLineStyle
  /// Connectors only: the side an attached end sits on (decision 70). nil = where the straight line meets the edge.
  public var startSide: CanvasSide? { didSet { extra["startSide"] = nil } }
  public var endSide: CanvasSide? { didSet { extra["endSide"] = nil } }
  /// Connectors only: how far the user dragged an elbow's middle run or a curve's middle from where it falls by itself
  /// (decision 70). Kept relative so the shape stays when cards move; nil = not adjusted.
  public var bend: CanvasPoint?
  public var extra: [String: JSONValue]

  public init(
    id: CanvasObjectID = .make(), kind: Kind, frame: CanvasRect = CanvasRect(x: 0, y: 0, width: 0, height: 0),
    rotation: Double = 0, text: String = "", color: String? = nil, group: String? = nil,
    episodes: [EpisodeID] = [], lore: [DocumentID] = [], start: CanvasEnd? = nil, end: CanvasEnd? = nil,
    lineStyle: CanvasLineStyle = CanvasLineStyle(), extra: [String: JSONValue] = [:]
  ) {
    self.id = id
    self.kind = kind
    self.frame = frame
    self.rotation = rotation
    self.text = text
    self.color = color
    self.group = group
    self.episodes = episodes
    self.lore = lore
    self.start = start
    self.end = end
    self.lineStyle = lineStyle
    startSide = nil
    endSide = nil
    bend = nil
    self.extra = extra
  }

  /// A kind from a newer app is kept as is; the app shows it as a placeholder box (F2).
  public struct Kind: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let card = Kind(rawValue: "card")
    public static let textBox = Kind(rawValue: "textBox")
    public static let connector = Kind(rawValue: "connector")

    public init(from decoder: Decoder) throws {
      rawValue = try decoder.singleValueContainer().decode(String.self)
    }
    public func encode(to encoder: Encoder) throws {
      var container = encoder.singleValueContainer()
      try container.encode(rawValue)
    }
  }

  private static let knownKeys: Set<String> = [
    "id", "kind", "x", "y", "width", "height", "rotation", "text", "color", "group", "episodes", "lore", "start", "end",
    "dashed", "arrow", "lineWidth", "startSide", "endSide", "route", "bend",
  ]

  private struct Key: CodingKey {
    let stringValue: String
    init(_ string: String) { stringValue = string }
    init?(stringValue: String) { self.stringValue = stringValue }
    var intValue: Int? { nil }
    init?(intValue: Int) { nil }
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: Key.self)
    func value<T: Decodable>(_ key: String, _ type: T.Type) throws -> T? { try container.decodeIfPresent(type, forKey: Key(key)) }
    id = try container.decode(CanvasObjectID.self, forKey: Key("id"))
    kind = try container.decode(Kind.self, forKey: Key("kind"))
    frame = CanvasRect(
      x: try value("x", Double.self) ?? 0, y: try value("y", Double.self) ?? 0,
      width: try value("width", Double.self) ?? 0, height: try value("height", Double.self) ?? 0)
    rotation = try value("rotation", Double.self) ?? 0
    text = try value("text", String.self) ?? ""
    color = try value("color", String.self)
    group = try value("group", String.self)
    episodes = try value("episodes", [EpisodeID].self) ?? []
    lore = try value("lore", [DocumentID].self) ?? []
    start = try value("start", CanvasEnd.self)
    end = try value("end", CanvasEnd.self)
    lineStyle = CanvasLineStyle(
      dashed: try value("dashed", Bool.self) ?? false, arrow: try value("arrow", Bool.self) ?? true,
      width: try value("lineWidth", Double.self),
      route: ((try? value("route", String.self)) ?? nil).flatMap(CanvasLineRoute.init) ?? .straight)
    bend = (try? value("bend", CanvasPoint.self)) ?? nil
    startSide = ((try? value("startSide", String.self)) ?? nil).flatMap(CanvasSide.init)
    endSide = ((try? value("endSide", String.self)) ?? nil).flatMap(CanvasSide.init)
    var extra: [String: JSONValue] = [:]
    for key in container.allKeys where !Self.knownKeys.contains(key.stringValue) {
      extra[key.stringValue] = try container.decode(JSONValue.self, forKey: key)
    }
    // A side this app doesn't know (newer app) draws as no side and is written back unchanged (F2).
    for (key, side) in [("startSide", startSide), ("endSide", endSide)] where side == nil {
      if let raw = try value(key, JSONValue.self) { extra[key] = raw }
    }
    if lineStyle.route == .straight, let raw = try value("route", JSONValue.self), raw != .string("straight") {
      extra["route"] = raw
    }
    self.extra = extra
  }

  /// Empty and default values are left out to keep large canvases small.
  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: Key.self)
    for (key, value) in extra where !Self.knownKeys.contains(key) { try container.encode(value, forKey: Key(key)) }
    try container.encode(id, forKey: Key("id"))
    try container.encode(kind, forKey: Key("kind"))
    if kind != .connector {
      try container.encode(frame.x, forKey: Key("x"))
      try container.encode(frame.y, forKey: Key("y"))
      try container.encode(frame.width, forKey: Key("width"))
      try container.encode(frame.height, forKey: Key("height"))
    }
    if rotation != 0 { try container.encode(rotation, forKey: Key("rotation")) }
    if !text.isEmpty { try container.encode(text, forKey: Key("text")) }
    try container.encodeIfPresent(color, forKey: Key("color"))
    try container.encodeIfPresent(group, forKey: Key("group"))
    if !episodes.isEmpty { try container.encode(episodes, forKey: Key("episodes")) }
    if !lore.isEmpty { try container.encode(lore, forKey: Key("lore")) }
    try container.encodeIfPresent(start, forKey: Key("start"))
    try container.encodeIfPresent(end, forKey: Key("end"))
    if kind == .connector {
      if lineStyle.dashed { try container.encode(true, forKey: Key("dashed")) }
      if !lineStyle.arrow { try container.encode(false, forKey: Key("arrow")) }
      try container.encodeIfPresent(lineStyle.width, forKey: Key("lineWidth"))
      if lineStyle.route != .straight {
        try container.encode(lineStyle.route.rawValue, forKey: Key("route"))
      } else if let raw = extra["route"] {
        try container.encode(raw, forKey: Key("route"))
      }
      try container.encodeIfPresent(bend, forKey: Key("bend"))
      for (key, side) in [("startSide", startSide), ("endSide", endSide)] {
        if let side {
          try container.encode(side, forKey: Key(key))
        } else if let raw = extra[key] {
          try container.encode(raw, forKey: Key(key))
        }
      }
    }
  }
}

/// Any JSON value, for fields kept without being understood.
public enum JSONValue: Codable, Equatable, Sendable {
  case null
  case bool(Bool)
  case number(Double)
  case string(String)
  case array([JSONValue])
  case object([String: JSONValue])

  public init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else {
      self = .object(try container.decode([String: JSONValue].self))
    }
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .null: try container.encodeNil()
    case .bool(let value): try container.encode(value)
    case .number(let value): try container.encode(value)
    case .string(let value): try container.encode(value)
    case .array(let value): try container.encode(value)
    case .object(let value): try container.encode(value)
    }
  }
}
