import Foundation

/// Unique episode ID. Used as the file name (`episodes/<ID>.md`) and never changes with order or title.
public struct EpisodeID: Hashable, Codable, Sendable, CustomStringConvertible {
  public let rawValue: String
  public init(rawValue: String) { self.rawValue = rawValue }
  /// New ID. Lowercase UUID (same name whether or not the file system is case-sensitive).
  public static func make() -> EpisodeID { EpisodeID(rawValue: UUID().uuidString.lowercased()) }
  public var description: String { rawValue }

  public init(from decoder: Decoder) throws {
    rawValue = try decodeFileNameID(from: decoder)
  }
  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

/// Unique ID of a materials document, plot, or tree folder. Documents use it as the file name (`lore/<ID>.md`, `plot/<ID>.md`);
/// folders have no file (decision 10 B: files never move, folders live only in `project.json`).
public struct DocumentID: Hashable, Codable, Sendable, CustomStringConvertible {
  public let rawValue: String
  public init(rawValue: String) { self.rawValue = rawValue }
  public static func make() -> DocumentID { DocumentID(rawValue: UUID().uuidString.lowercased()) }
  public var description: String { rawValue }

  public init(from decoder: Decoder) throws {
    rawValue = try decodeFileNameID(from: decoder)
  }
  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

/// Unique image ID. The part of the file name (`images/<ID>.<ext>`) before the extension. The extension lives in the manuscript line.
public struct ImageID: Hashable, Codable, Sendable, CustomStringConvertible {
  public let rawValue: String
  public init(rawValue: String) { self.rawValue = rawValue }
  public static func make() -> ImageID { ImageID(rawValue: UUID().uuidString.lowercased()) }
  public var description: String { rawValue }

  /// ID from a file name inside `images/`: the UUID of an app-made `<UUID>.<ext>`, else the whole name.
  /// A file the writer put there keeps its extension in the ID, so `표지.png` and `표지.jpg` don't share one name.
  /// The UUID is lowercased like `make()`: the disk ignores case, so an uppercased line still shows that file and should keep its name.
  public init(fileName: String) {
    let base = (fileName as NSString).deletingPathExtension
    rawValue = UUID(uuidString: base) != nil ? base.lowercased() : fileName
  }

  /// The ID the writer's own files had before they kept their extension (`표지`). Names saved under it still apply.
  static func legacy(fileName: String) -> ImageID {
    ImageID(rawValue: (fileName as NSString).deletingPathExtension)
  }

  public init(from decoder: Decoder) throws {
    rawValue = try decodeFileNameID(from: decoder)
  }
  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

/// Unique episode group ID. Unrelated to files; exists only in `project.json`.
public struct GroupID: Hashable, Codable, Sendable, CustomStringConvertible {
  public let rawValue: String
  public init(rawValue: String) { self.rawValue = rawValue }
  public static func make() -> GroupID { GroupID(rawValue: UUID().uuidString.lowercased()) }
  public var description: String { rawValue }

  public init(from decoder: Decoder) throws {
    rawValue = try decoder.singleValueContainer().decode(String.self)
  }
  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

/// Read an ID used as a file name. `project.json` can be edited outside the app, so values escaping the path (`/`, `.`, `..`, NUL)
/// are rejected. Accepting them would write outside the project folder like `episodes/../../x.md`. Throwing treats `project.json` as broken and recovers.
private func decodeFileNameID(from decoder: Decoder) throws -> String {
  let container = try decoder.singleValueContainer()
  let raw = try container.decode(String.self)
  guard !raw.isEmpty, raw != ".", raw != "..", !raw.contains("/"), !raw.contains("\0") else {
    throw DecodingError.dataCorruptedError(in: container, debugDescription: "파일 이름으로 쓸 수 없는 ID")
  }
  return raw
}
