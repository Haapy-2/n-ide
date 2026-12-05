import Foundation

/// File locations inside the project folder. Paths derive solely from the project folder URL passed in.
///
/// ```
/// 내작품.novel/
///   project.json
///   project.json.bak
///   episodes/<episodeID>.md
///   notes/<noteID>.md
///   snapshots/<episodeID>/<time>-<kind>.md (+ memo in .memo)
/// ```
public struct ProjectLayout: Sendable {
  public let root: URL

  public init(root: URL) { self.root = root }

  public var projectFile: URL { root.appending(path: "project.json", directoryHint: .notDirectory) }
  /// Last good copy. Recover from here when `project.json` is broken.
  public var projectBackupFile: URL { root.appending(path: "project.json.bak", directoryHint: .notDirectory) }
  public var episodesFolder: URL { root.appending(path: "episodes", directoryHint: .isDirectory) }
  /// Format 1·2 note bodies. Only read, as the fallback for a materials document not yet saved into `lore/`.
  public var notesFolder: URL { root.appending(path: "notes", directoryHint: .isDirectory) }
  public var loreFolder: URL { root.appending(path: "lore", directoryHint: .isDirectory) }
  public var plotFolder: URL { root.appending(path: "plot", directoryHint: .isDirectory) }
  public var snapshotsFolder: URL { root.appending(path: "snapshots", directoryHint: .isDirectory) }
  public var imagesFolder: URL { root.appending(path: "images", directoryHint: .isDirectory) }

  /// File of an image line's `.project` source. The name comes from `ImageLine` (no `/`, `..`), so it stays inside `images/`.
  public func imageFile(named fileName: String) -> URL {
    imagesFolder.appending(path: fileName, directoryHint: .notDirectory)
  }

  public func episodeFile(_ id: EpisodeID) -> URL {
    episodesFolder.appending(path: "\(id.rawValue).md", directoryHint: .notDirectory)
  }

  public func snapshotFolder(_ id: EpisodeID) -> URL {
    snapshotsFolder.appending(path: id.rawValue, directoryHint: .isDirectory)
  }

  public func legacyNoteFile(_ id: DocumentID) -> URL {
    notesFolder.appending(path: "\(id.rawValue).md", directoryHint: .notDirectory)
  }

  public func loreFile(_ id: DocumentID) -> URL {
    loreFolder.appending(path: "\(id.rawValue).md", directoryHint: .notDirectory)
  }

  public func plotMemoFile(_ id: DocumentID) -> URL {
    plotFolder.appending(path: "\(id.rawValue).md", directoryHint: .notDirectory)
  }

  public func canvasFile(_ id: DocumentID) -> URL {
    plotFolder.appending(path: "\(id.rawValue).canvas.json", directoryHint: .notDirectory)
  }

  /// Canvas snapshots sit beside episode snapshots; plot IDs never equal episode IDs, and these aren't `.md`.
  public func canvasSnapshotFolder(_ id: DocumentID) -> URL {
    snapshotsFolder.appending(path: id.rawValue, directoryHint: .isDirectory)
  }

  public func canvasBackupFile(_ id: DocumentID) -> URL {
    plotFolder.appending(path: "\(id.rawValue).canvas.json.bak", directoryHint: .notDirectory)
  }
}
