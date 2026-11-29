import Foundation

/// Which pictures nothing points at any more, for the "안 쓰는 그림 정리" menu and the panel's single Trash (PLAN ch.19 G2, decision 57).
/// A picture counts as used when a body or any snapshot has a line for it, so restoring a snapshot never shows a broken box.
public enum ImageCleanup {
  public enum Place: Sendable, Equatable {
    case manuscript
    case snapshot
  }

  public struct Scan: Sendable, Equatable {
    /// Pictures a listed episode's body points at.
    public var inManuscripts: Set<String> = []
    /// Pictures only snapshots point at (bodies win: a name in both is in `inManuscripts` only).
    public var inSnapshots: Set<String> = []
    /// Files that couldn't be read. Their lines are unknown, so nothing may be called unused.
    public var unreadable: [URL] = []

    public init() {}

    public var isComplete: Bool { unreadable.isEmpty }

    public func place(of fileName: String) -> Place? {
      if inManuscripts.contains(fileName) { return .manuscript }
      if inSnapshots.contains(fileName) { return .snapshot }
      return nil
    }

    /// Files in `images/` that nothing points at, in the given order. Empty when the scan is incomplete.
    public func unused(_ files: [String]) -> [String] {
      guard isComplete else { return [] }
      return files.filter { place(of: $0) == nil }
    }
  }
}

extension ProjectStore {
  /// Reads every listed body (`liveTexts` wins over the file: unsaved edits) and every snapshot of every episode folder,
  /// trashed episodes included (⌘Z can bring them back). Run off the main thread.
  public func scanImageUse(episodes: [EpisodeID], liveTexts: [EpisodeID: String]) -> ImageCleanup.Scan {
    var scan = ImageCleanup.Scan()
    for id in episodes {
      if let text = liveTexts[id] {
        scan.inManuscripts.formUnion(ImageUsage.occurrences(in: text).map(\.fileName))
        continue
      }
      let url = layout.episodeFile(id)
      guard let names = Self.imageNames(at: url) else {
        scan.unreadable.append(url)
        continue
      }
      scan.inManuscripts.formUnion(names)
    }
    for url in snapshotFiles(&scan) {
      guard let names = Self.imageNames(at: url) else {
        scan.unreadable.append(url)
        continue
      }
      scan.inSnapshots.formUnion(names)
    }
    scan.inSnapshots.subtract(scan.inManuscripts)
    return scan
  }

  /// Every `.md` under `snapshots/<id>/`. A folder that can't be listed goes to `unreadable`.
  private func snapshotFiles(_ scan: inout ImageCleanup.Scan) -> [URL] {
    let manager = FileManager.default
    let root = layout.snapshotsFolder
    guard manager.fileExists(atPath: root.path(percentEncoded: false)) else { return [] }
    guard let folders = try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
    else {
      scan.unreadable.append(root)
      return []
    }
    var files: [URL] = []
    for folder in folders where folder.hasDirectoryPath || Self.isDirectory(folder) {
      guard let urls = try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
      else {
        scan.unreadable.append(folder)
        continue
      }
      files += urls.filter { $0.pathExtension == "md" }
    }
    return files
  }

  /// nil when unreadable. Lines are ASCII, so a body that isn't valid UTF-8 is still decoded leniently rather than counted unreadable.
  private static func imageNames(at url: URL) -> [String]? {
    guard let data = FileManager.default.contents(atPath: url.path(percentEncoded: false)) else {
      return FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) ? nil : []
    }
    // Most snapshots have no picture line: skip them without decoding.
    guard data.range(of: Data("![](".utf8)) != nil else { return [] }
    return ImageUsage.occurrences(in: String(decoding: data, as: UTF8.self)).map(\.fileName)
  }

  private static func isDirectory(_ url: URL) -> Bool {
    var isDirectory: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory)
      && isDirectory.boolValue
  }
}
