import Foundation

/// One row of the materials or plot tree (PLAN ch.20 #1·#2).
public struct TreeItem: Codable, Equatable, Sendable, Identifiable {
  public let id: DocumentID
  /// Shown as "제목 없음" when empty.
  public var title: String
  public var kind: Kind
  /// Folder contents in order. nil for documents.
  public var children: [TreeItem]?
  /// Episodes a materials document is linked to (decision 40). Stored by ID only; numbers and titles are read when shown.
  public var episodes: [EpisodeID]

  public init(
    id: DocumentID = .make(), title: String = "", kind: Kind, children: [TreeItem]? = nil, episodes: [EpisodeID] = []
  ) {
    self.id = id
    self.title = title
    self.kind = kind
    self.children = kind == .folder ? (children ?? []) : children
    self.episodes = episodes
  }

  public var isFolder: Bool { kind == .folder }

  /// A kind written by a newer app is kept as is so saving doesn't erase it (PLAN ch.20 F2); the app shows it as a plain document.
  public struct Kind: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let folder = Kind(rawValue: "folder")
    public static let character = Kind(rawValue: "character")
    public static let world = Kind(rawValue: "world")
    public static let document = Kind(rawValue: "document")
    public static let plot = Kind(rawValue: "plot")

    public init(from decoder: Decoder) throws {
      rawValue = try decoder.singleValueContainer().decode(String.self)
    }
    public func encode(to encoder: Encoder) throws {
      var container = encoder.singleValueContainer()
      try container.encode(rawValue)
    }
  }

  private enum CodingKeys: String, CodingKey { case id, title, kind, children, episodes }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(DocumentID.self, forKey: .id)
    title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
    kind = try container.decode(Kind.self, forKey: .kind)
    children = try container.decodeIfPresent([TreeItem].self, forKey: .children)
    if kind == .folder, children == nil { children = [] }
    episodes = try container.decodeIfPresent([EpisodeID].self, forKey: .episodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(title, forKey: .title)
    try container.encode(kind, forKey: .kind)
    try container.encodeIfPresent(children, forKey: .children)
    if !episodes.isEmpty { try container.encode(episodes, forKey: .episodes) }
  }
}

/// Pure operations on a tree (an ordered list of top-level items).
public enum DocumentTree {
  /// Every non-folder item, depth first in visible order.
  public static func documents(in items: [TreeItem]) -> [TreeItem] {
    items.flatMap { $0.isFolder ? documents(in: $0.children ?? []) : [$0] }
  }

  public static func ids(in items: [TreeItem]) -> Set<DocumentID> {
    Set(items.flatMap { [$0.id] + ids(in: $0.children ?? []) })
  }

  /// Drop every later item whose ID already appeared anywhere in the tree (hand edits or sync glitches);
  /// lookups by ID assume uniqueness. Files are untouched. IDs in `excluding` are dropped too (already used by the other tree).
  public static func uniqued(_ items: [TreeItem], excluding: Set<DocumentID> = []) -> [TreeItem] {
    var seen = excluding
    return uniqued(items, &seen)
  }

  private static func uniqued(_ items: [TreeItem], _ seen: inout Set<DocumentID>) -> [TreeItem] {
    var result: [TreeItem] = []
    for var item in items where seen.insert(item.id).inserted {
      if let children = item.children { item.children = uniqued(children, &seen) }
      result.append(item)
    }
    return result
  }
}
