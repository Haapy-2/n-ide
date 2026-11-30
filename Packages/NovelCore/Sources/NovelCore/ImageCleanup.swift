import Foundation

/// Which pictures nothing points at any more, for the "안 쓰는 그림 정리" menu and the panel's single Trash (PLAN ch.19 G2, decision 57).
/// A picture counts as used when a body or any snapshot has a line for it, so restoring a snapshot never shows a broken box.
public enum ImageCleanup {
  public enum Place: Sendable, Equatable {
    case manuscript
    /// Only an episode in the Trash uses it (⌘Z can bring that episode back).
    case trashedEpisode
    case snapshot
  }

  public struct Scan: Sendable, Equatable {
    /// Pictures a listed episode's body points at.
    public var inManuscripts: Set<String> = []
    /// Pictures only Trash episodes point at (bodies win).
    public var inTrashedEpisodes: Set<String> = []
    /// Pictures only snapshots point at (bodies win: a name in both is in `inManuscripts` only).
    public var inSnapshots: Set<String> = []
    /// Files that couldn't be read. Their lines are unknown, so nothing may be called unused.
    public var unreadable: [URL] = []

    public init() {}

    public var isComplete: Bool { unreadable.isEmpty }

    /// Lines match files the way the disk does (`ImageUsage.FileNames`): a line naming `Cat.PNG` keeps `cat.png`.
    public func place(of fileName: String) -> Place? {
      places(of: [fileName])[fileName]
    }

    /// `place(of:)` for many files, building each lookup once. Files nothing points at are absent.
    public func places(of files: [String]) -> [String: Place] {
      let lookups: [(ImageUsage.FileNames, Place)] = [
        (.init(inManuscripts), .manuscript), (.init(inTrashedEpisodes), .trashedEpisode), (.init(inSnapshots), .snapshot),
      ]
      var found: [String: Place] = [:]
      for file in files {
        found[file] = lookups.first { $0.0.match(file) != nil }?.1
      }
      return found
    }

    /// Files in `images/` that nothing points at, in the given order. Empty when the scan is incomplete.
    public func unused(_ files: [String]) -> [String] {
      guard isComplete else { return [] }
      let used = places(of: files)
      return files.filter { used[$0] == nil }
    }
  }
}

extension ProjectStore {
  /// Reads every body file in `episodes/` (listed or not yet adopted), every materials document and plot memo (and format 2 note), `extraBodies` (episodes in the Trash that
  /// ⌘Z can bring back) and every snapshot of every episode folder. `liveTexts` wins over a body file: unsaved edits.
  /// Run off the main thread.
  public func scanImageUse(liveTexts: [EpisodeID: String], extraBodies: [URL] = []) -> ImageCleanup.Scan {
    var scan = ImageCleanup.Scan()
    for text in liveTexts.values {
      scan.inManuscripts.formUnion(ImageUsage.occurrences(in: text).map(\.fileName))
    }
    let live = Set(liveTexts.keys.map { layout.episodeFile($0).lastPathComponent })
    let bodies = markdownFiles(in: layout.episodesFolder, &scan).filter { !live.contains($0.lastPathComponent) }
    let documents = [layout.loreFolder, layout.notesFolder, layout.plotFolder].flatMap { markdownFiles(in: $0, &scan) }
    for url in bodies + documents {
      guard let names = Self.imageNames(at: url) else {
        scan.unreadable.append(url)
        continue
      }
      scan.inManuscripts.formUnion(names)
    }
    for url in extraBodies {
      guard let names = Self.imageNames(at: url) else {
        scan.unreadable.append(url)
        continue
      }
      scan.inTrashedEpisodes.formUnion(names)
    }
    for url in snapshotFiles(&scan) {
      guard let names = Self.imageNames(at: url) else {
        scan.unreadable.append(url)
        continue
      }
      scan.inSnapshots.formUnion(names)
    }
    scan.inTrashedEpisodes.subtract(scan.inManuscripts)
    scan.inSnapshots.subtract(scan.inManuscripts.union(scan.inTrashedEpisodes))
    return scan
  }

  /// `.md` files directly in `folder`. A missing folder is empty; one that can't be listed goes to `unreadable`.
  private func markdownFiles(in folder: URL, _ scan: inout ImageCleanup.Scan) -> [URL] {
    guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else { return [] }
    guard let urls = try? FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
    else {
      scan.unreadable.append(folder)
      return []
    }
    return urls.filter { $0.pathExtension == "md" }
  }

  /// Every `.md` under `snapshots/<id>/`. A folder that can't be listed goes to `unreadable`.
  private func snapshotFiles(_ scan: inout ImageCleanup.Scan) -> [URL] {
    let root = layout.snapshotsFolder
    guard FileManager.default.fileExists(atPath: root.path(percentEncoded: false)) else { return [] }
    guard let folders = try? FileManager.default.contentsOfDirectory(
      at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
    else {
      scan.unreadable.append(root)
      return []
    }
    return folders.filter(Self.isDirectory).flatMap { markdownFiles(in: $0, &scan) }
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
