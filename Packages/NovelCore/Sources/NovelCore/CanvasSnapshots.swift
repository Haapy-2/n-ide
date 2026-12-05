import Foundation

/// One canvas snapshot (decision 60): `snapshots/<plotID>/<time>-<kind>[-n].canvas.json`, the canvas JSON as saved.
/// Same UTC time stamp as episode snapshots, so names sort in time order.
public struct CanvasSnapshot: Hashable, Sendable, Identifiable {
  public let plotID: DocumentID
  public let kind: SnapshotKind
  public let date: Date
  public let url: URL
  let stamp: String
  let sequence: Int

  public var id: String { url.lastPathComponent }

  static let suffix = ".canvas.json"

  init?(url: URL, plotID: DocumentID) {
    let name = url.lastPathComponent
    guard !name.hasPrefix("."), name.hasSuffix(Self.suffix) else { return nil }
    let parts = name.dropLast(Self.suffix.count).split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3 || parts.count == 4, let kind = SnapshotKind(rawValue: String(parts[2])) else { return nil }
    var sequence = 1
    if parts.count == 4 {
      guard let number = Int(parts[3]), number >= 2 else { return nil }
      sequence = number
    }
    let stamp = "\(parts[0])-\(parts[1])"
    // Borrow the episode snapshot parser for the time part; only UTC names are ever written here.
    let probe = url.deletingLastPathComponent().appending(path: "\(stamp)-\(kind.rawValue).md")
    guard stamp.hasSuffix("Z"), let parsed = Snapshot(url: probe, episodeID: EpisodeID(rawValue: plotID.rawValue)) else {
      return nil
    }
    self.plotID = plotID
    self.kind = kind
    self.date = parsed.date
    self.url = url
    self.stamp = stamp
    self.sequence = sequence
  }
}

extension ProjectStore {
  /// Keep canvas bytes as a snapshot. Never overwrites one; same-second ones get `-2`, `-3`.
  /// With `skipIfSameAsLatest`, nothing is taken (nil) when the bytes equal the latest snapshot.
  @discardableResult
  public func writeCanvasSnapshot(
    _ data: Data, plot id: DocumentID, kind: SnapshotKind, at date: Date = Date(), skipIfSameAsLatest: Bool = false
  ) throws -> CanvasSnapshot? {
    let existing = try canvasSnapshots(of: id)
    if skipIfSameAsLatest, let latest = existing.last,
      FileManager.default.contents(atPath: latest.url.path(percentEncoded: false)) == data
    {
      return nil
    }
    let folder = layout.canvasSnapshotFolder(id)
    try createFolderInsideProject(folder)
    let stamp = Snapshot.stamp(for: date)
    let base = "\(stamp)-\(kind.rawValue)"
    // Numbered per second across kinds, so a conflict and the external snapshot right after it keep their order.
    var number = (existing.filter { $0.stamp == stamp }.map(\.sequence).max() ?? 0) + 1
    while true {
      let name = number == 1 ? "\(base)\(CanvasSnapshot.suffix)" : "\(base)-\(number)\(CanvasSnapshot.suffix)"
      let url = folder.appending(path: name, directoryHint: .notDirectory)
      do {
        try AtomicFile.write(data, to: url, replacing: false)
        guard let snapshot = CanvasSnapshot(url: url, plotID: id) else {
          throw ProjectError.writeFailed(url, reason: "스냅샷 이름을 읽을 수 없음")
        }
        return snapshot
      } catch is AtomicFile.AlreadyExists {
        number += 1
      }
    }
  }

  /// Oldest first. Episode snapshots (`.md`) and unknown files in the same folder are ignored.
  public func canvasSnapshots(of id: DocumentID) throws -> [CanvasSnapshot] {
    let folder = layout.canvasSnapshotFolder(id)
    guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else { return [] }
    let urls = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
    return urls.compactMap { CanvasSnapshot(url: $0, plotID: id) }.sorted { ($0.stamp, $0.sequence) < ($1.stamp, $1.sequence) }
  }

  public func readCanvasSnapshot(_ snapshot: CanvasSnapshot) throws -> CanvasFile {
    guard let data = FileManager.default.contents(atPath: snapshot.url.path(percentEncoded: false)) else {
      throw ProjectError.unreadableCanvas(snapshot.url)
    }
    guard let canvas = try? JSONDecoder().decode(CanvasFile.self, from: data) else {
      throw ProjectError.corruptCanvas(snapshot.url)
    }
    return canvas.repaired().canvas
  }

  /// Delete the oldest prunable snapshots (`leave` and the like) beyond `limit`; others are never deleted. Returns what was deleted.
  @discardableResult
  public func pruneCanvasSnapshots(of id: DocumentID, keeping limit: Int) throws -> [CanvasSnapshot] {
    let prunable = try canvasSnapshots(of: id).filter(\.kind.isPrunable)
    guard prunable.count > limit else { return [] }
    let doomed = Array(prunable.prefix(prunable.count - limit))
    for snapshot in doomed { try FileManager.default.removeItem(at: snapshot.url) }
    return doomed
  }
}
