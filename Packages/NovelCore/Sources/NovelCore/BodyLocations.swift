import Foundation

/// Which tree an editor body belongs to, when it isn't an episode. Materials documents and plot memos are edited, saved, snapshotted
/// and protected by the same code as episodes (decision 58), keyed by their ID (UUIDs never collide across trees);
/// only the file differs. Shared by every copy of one `ProjectStore`, and read from any thread.
public final class BodyLocations: @unchecked Sendable {
  private let lock = NSLock()
  private var shelves: [String: DocumentShelf] = [:]

  public init() {}

  public func shelf(of id: EpisodeID) -> DocumentShelf? {
    lock.withLock { shelves[id.rawValue] }
  }

  /// Replace with the documents now in both trees (folders have no body).
  public func update(from project: ProjectFile) {
    var map: [String: DocumentShelf] = [:]
    for item in DocumentTree.documents(in: project.lore) { map[item.id.rawValue] = .lore }
    for item in DocumentTree.documents(in: project.plots) { map[item.id.rawValue] = .plots }
    lock.withLock { shelves = map }
  }
}

extension DocumentID {
  /// The same ID in the editor's episode-keyed machinery (see `BodyLocations`).
  public var bodyID: EpisodeID { EpisodeID(rawValue: rawValue) }
}

extension ProjectStore {
  /// The file an editor body lives in: an episode, or a materials document or plot memo registered in `bodies`.
  public func bodyFile(_ id: EpisodeID) -> URL {
    guard let shelf = bodies.shelf(of: id) else { return layout.episodeFile(id) }
    let document = DocumentID(rawValue: id.rawValue)
    if shelf == .lore {
      let file = layout.loreFile(document)
      let legacy = layout.legacyNoteFile(document)
      // Format 2 notes are read from `notes/` until first saved; that save goes to `lore/` (`writableBodyFile`).
      if !FileManager.default.fileExists(atPath: file.path(percentEncoded: false)),
        FileManager.default.fileExists(atPath: legacy.path(percentEncoded: false))
      {
        return legacy
      }
    }
    return shelf.file(document, in: layout)
  }

  /// Where a save goes. Never `notes/`, and `lore/`/`plot/` are created for projects made before format 3.
  func writableBodyFile(_ id: EpisodeID) throws -> URL {
    guard let shelf = bodies.shelf(of: id) else { return layout.episodeFile(id) }
    try createFolderInsideProject(shelf.folder(in: layout))
    return shelf.file(DocumentID(rawValue: id.rawValue), in: layout)
  }
}
