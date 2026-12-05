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

extension DocumentTree {
  /// Where an item sits: its folder (nil = top level) and index inside it.
  public struct Place: Equatable, Sendable {
    public var parent: DocumentID?
    public var index: Int

    public init(parent: DocumentID?, index: Int) {
      self.parent = parent
      self.index = index
    }
  }

  public static func item(_ id: DocumentID, in items: [TreeItem]) -> TreeItem? {
    for item in items {
      if item.id == id { return item }
      if let found = self.item(id, in: item.children ?? []) { return found }
    }
    return nil
  }

  public static func place(of id: DocumentID, in items: [TreeItem], parent: DocumentID? = nil) -> Place? {
    for (index, item) in items.enumerated() {
      if item.id == id { return Place(parent: parent, index: index) }
      if let found = place(of: id, in: item.children ?? [], parent: item.id) { return found }
    }
    return nil
  }

  /// Insert at `place`, clamping the index. A missing or non-folder parent puts it at the top level.
  public static func inserting(_ new: TreeItem, at place: Place, in items: [TreeItem]) -> [TreeItem] {
    guard let parent = place.parent, item(parent, in: items)?.isFolder == true else {
      var items = items
      items.insert(new, at: min(max(place.index, 0), items.count))
      return items
    }
    return mapping(items) { folder in
      guard folder.id == parent else { return folder }
      var folder = folder
      var children = folder.children ?? []
      children.insert(new, at: min(max(place.index, 0), children.count))
      folder.children = children
      return folder
    }
  }

  /// The item (with everything inside it) and where it was. nil if absent.
  public static func removing(_ id: DocumentID, from items: [TreeItem]) -> (items: [TreeItem], removed: TreeItem, place: Place)? {
    guard let place = place(of: id, in: items), let removed = item(id, in: items) else { return nil }
    return (removingAll([id], from: items), removed, place)
  }

  public static func renaming(_ id: DocumentID, to title: String, in items: [TreeItem]) -> [TreeItem] {
    mapping(items) { item in
      guard item.id == id else { return item }
      var item = item
      item.title = title
      return item
    }
  }

  /// Move to the end of `folder` (nil = top level). Unchanged when the target is the item itself, inside it, or not a folder.
  public static func moving(_ id: DocumentID, into folder: DocumentID?, in items: [TreeItem]) -> [TreeItem] {
    guard let moved = item(id, in: items) else { return items }
    if let folder {
      guard folder != id, item(folder, in: items)?.isFolder == true, !ids(in: moved.children ?? []).contains(folder)
      else { return items }
    }
    let without = removingAll([id], from: items)
    let count = folder.flatMap { item($0, in: without)?.children?.count } ?? without.count
    return inserting(moved, at: Place(parent: folder, index: count), in: without)
  }

  /// Move to `place` (the index counts the tree before the move, as a list drop does). Unchanged when the target parent is
  /// the item itself, inside it, or not a folder.
  public static func moving(_ id: DocumentID, to place: Place, in items: [TreeItem]) -> [TreeItem] {
    guard let moved = item(id, in: items), let from = self.place(of: id, in: items) else { return items }
    if let parent = place.parent {
      guard parent != id, item(parent, in: items)?.isFolder == true, !ids(in: moved.children ?? []).contains(parent)
      else { return items }
    }
    var index = place.index
    if from.parent == place.parent, from.index < index { index -= 1 }
    return inserting(moved, at: Place(parent: place.parent, index: index), in: removingAll([id], from: items))
  }

  /// Replace a folder with its contents in the same spot. Nothing inside is removed.
  public static func ungrouping(_ folder: DocumentID, in items: [TreeItem]) -> [TreeItem] {
    items.flatMap { item -> [TreeItem] in
      if item.id == folder, item.isFolder { return item.children ?? [] }
      var item = item
      if let children = item.children { item.children = ungrouping(folder, in: children) }
      return [item]
    }
  }

  /// Folders a given item may move into: every folder except itself and those inside it, with their depth for indenting.
  public static func folders(in items: [TreeItem], excluding id: DocumentID? = nil, depth: Int = 0) -> [(item: TreeItem, depth: Int)] {
    items.flatMap { item -> [(item: TreeItem, depth: Int)] in
      guard item.isFolder, item.id != id else { return [] }
      return [(item, depth)] + folders(in: item.children ?? [], excluding: id, depth: depth + 1)
    }
  }

  private static func removingAll(_ removed: Set<DocumentID>, from items: [TreeItem]) -> [TreeItem] {
    items.compactMap { item in
      guard !removed.contains(item.id) else { return nil }
      var item = item
      if let children = item.children { item.children = removingAll(removed, from: children) }
      return item
    }
  }

  private static func mapping(_ items: [TreeItem], _ transform: (TreeItem) -> TreeItem) -> [TreeItem] {
    items.map { item in
      var item = transform(item)
      if let children = item.children { item.children = mapping(children, transform) }
      return item
    }
  }
}

/// Which tree: materials (`lore/`) or plots (`plot/`, the memo file).
public enum DocumentShelf: Sendable, Hashable, CaseIterable {
  case lore
  case plots

  public func folder(in layout: ProjectLayout) -> URL {
    switch self {
    case .lore: layout.loreFolder
    case .plots: layout.plotFolder
    }
  }

  public func file(_ id: DocumentID, in layout: ProjectLayout) -> URL {
    switch self {
    case .lore: layout.loreFile(id)
    case .plots: layout.plotMemoFile(id)
    }
  }
}

extension ProjectStore {
  public func writeDocument(_ text: String, id: DocumentID, in shelf: DocumentShelf) throws {
    switch shelf {
    case .lore: try writeLore(text, id: id)
    case .plots: try writePlotMemo(text, id: id)
    }
  }

  /// The document's files that exist now: what moving it to the Trash has to move. A materials document migrated from format 2
  /// and never saved has only its `notes/` body.
  public func existingFiles(of id: DocumentID, in shelf: DocumentShelf) -> [URL] {
    var files = [shelf.file(id, in: layout)]
    if shelf == .lore { files.append(layout.legacyNoteFile(id)) }
    return files.filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
  }
}
