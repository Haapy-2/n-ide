import Foundation

public enum CanvasWrite: Equatable, Sendable {
  /// The bytes now on disk.
  case written(Data)
  /// The file isn't what the app last saw; nothing was written.
  case changedOnDisk
}

public enum CanvasOnDisk: Equatable, Sendable {
  case missing
  case corrupt
  /// Repaired for showing; the bytes are the file as it is.
  case canvas(CanvasFile, Data)
}

/// How a canvas was read.
public enum CanvasOpen: Equatable, Sendable {
  /// No file yet: a new, empty canvas. Nothing is written until the first save.
  case new
  /// `repaired`: some objects couldn't be read or were out of range and were fixed item by item (C3). The file is unchanged until saved.
  case loaded(repaired: Bool)
  /// The file was broken or missing; the backup was used and saved, and a broken file was kept as `.broken-<time>`.
  case fromBackup
}

extension ProjectStore {
  /// Read a plot's canvas. Never writes over a file it couldn't read:
  /// unreadable (permissions, a cloud file not downloaded, L8) and newer-format (C4) files throw and stay as they are,
  /// and a broken file with no usable backup throws `corruptCanvas` so the app can show it read-only.
  public func readCanvas(_ id: DocumentID) throws -> (canvas: CanvasFile, how: CanvasOpen) {
    let file = layout.canvasFile(id)
    switch try Self.decodeCanvas(at: file) {
    case .decoded(let canvas):
      let repaired = canvas.repaired()
      return (repaired.canvas, .loaded(repaired: repaired.changed))
    case .missing:
      guard case .decoded(let backup) = try Self.decodeCanvas(at: layout.canvasBackupFile(id)) else {
        return (CanvasFile(), .new)
      }
      let canvas = backup.repaired().canvas
      try writeCanvasFile(canvas, to: file)
      return (canvas, .fromBackup)
    case .corrupt:
      guard case .decoded(let backup) = try Self.decodeCanvas(at: layout.canvasBackupFile(id)) else {
        throw ProjectError.corruptCanvas(file)
      }
      let canvas = backup.repaired().canvas
      try setAside(file)
      try writeCanvasFile(canvas, to: file)
      return (canvas, .fromBackup)
    }
  }

  /// Save a canvas atomically, keeping the current valid file as `.canvas.json.bak` first.
  /// Refuses to replace a newer-format or unreadable file, and keeps a broken one as `.broken-<time>` instead of replacing it.
  public func writeCanvas(_ canvas: CanvasFile, id: DocumentID) throws {
    _ = try writeCanvas(canvas, id: id, ifDiskIs: nil, checkingDisk: false)
  }

  /// As `writeCanvas`, but writes only if the valid file on disk still has `baseline`'s bytes (what the app last read or wrote),
  /// so a change made outside the app (iPad, iCloud, C5) is never overwritten unseen. A missing or broken file is no such change.
  public func writeCanvas(_ canvas: CanvasFile, id: DocumentID, ifDiskIs baseline: Data?) throws -> CanvasWrite {
    try writeCanvas(canvas, id: id, ifDiskIs: baseline, checkingDisk: true)
  }

  private func writeCanvas(_ canvas: CanvasFile, id: DocumentID, ifDiskIs baseline: Data?, checkingDisk: Bool) throws
    -> CanvasWrite
  {
    let file = layout.canvasFile(id)
    // Only the header is read: a save runs often, and the header parse already fails on broken JSON.
    switch try Self.readHeader(at: file) {
    case .valid(let data) where checkingDisk && data == baseline:
      try? AtomicFile.write(data, to: layout.canvasBackupFile(id))
    case .valid(let data):
      // Bytes we haven't seen may parse as a header yet not as a canvas (another tool's file):
      // that is broken, as `canvasOnDisk` says, so it is kept aside, never taken as an outside change or as the backup.
      guard (try? JSONDecoder().decode(CanvasFile.self, from: data)) != nil else {
        try setAside(file)
        break
      }
      if checkingDisk { return .changedOnDisk }
      try? AtomicFile.write(data, to: layout.canvasBackupFile(id))
    case .missing:
      try createFolderInsideProject(layout.plotFolder)
    case .corrupt:
      try setAside(file)
    }
    return .written(try writeCanvasFile(canvas, to: file))
  }

  /// The canvas on disk as it is, without repairing or writing anything (for checking outside changes).
  public func canvasOnDisk(_ id: DocumentID) throws -> CanvasOnDisk {
    switch try Self.readHeader(at: layout.canvasFile(id)) {
    case .valid(let data):
      guard let canvas = try? JSONDecoder().decode(CanvasFile.self, from: data) else { return .corrupt }
      return .canvas(canvas.repaired().canvas, data)
    case .missing: return .missing
    case .corrupt: return .corrupt
    }
  }

  @discardableResult
  private func writeCanvasFile(_ canvas: CanvasFile, to file: URL) throws -> Data {
    do {
      let data = try canvas.diskData()
      try AtomicFile.write(data, to: file)
      return data
    } catch let error as ProjectError {
      throw error
    } catch {
      throw ProjectError.writeFailed(file, reason: error.localizedDescription, problem: WriteProblem(error: error))
    }
  }

  private enum CanvasRead {
    case decoded(CanvasFile)
    case missing
    case corrupt
  }

  private enum HeaderRead {
    /// A canvas this app may read and replace; the bytes as read.
    case valid(Data)
    case missing
    case corrupt
  }

  private static func readHeader(at url: URL) throws -> HeaderRead {
    let path = url.path(percentEncoded: false)
    guard let data = FileManager.default.contents(atPath: path) else {
      if FileManager.default.fileExists(atPath: path) { throw ProjectError.unreadableCanvas(url) }
      return .missing
    }
    guard let header = try? JSONDecoder().decode(VersionHeader.self, from: data) else { return .corrupt }
    guard header.schemaVersion <= CanvasFile.currentSchemaVersion else {
      throw ProjectError.newerSchemaVersion(found: header.schemaVersion, supported: CanvasFile.currentSchemaVersion)
    }
    return .valid(data)
  }

  private static func decodeCanvas(at url: URL) throws -> CanvasRead {
    switch try readHeader(at: url) {
    case .valid(let data):
      guard let canvas = try? JSONDecoder().decode(CanvasFile.self, from: data) else { return .corrupt }
      return .decoded(canvas)
    case .missing: return .missing
    case .corrupt: return .corrupt
    }
  }

  private func setAside(_ file: URL) throws {
    let fileManager = FileManager.default
    let stamp = Int(Date().timeIntervalSince1970)
    var aside = file.deletingLastPathComponent().appending(path: "\(file.lastPathComponent).broken-\(stamp)")
    var number = 2
    while fileManager.fileExists(atPath: aside.path(percentEncoded: false)) {
      aside = file.deletingLastPathComponent().appending(path: "\(file.lastPathComponent).broken-\(stamp)-\(number)")
      number += 1
    }
    try fileManager.moveItem(at: file, to: aside)
  }
}
