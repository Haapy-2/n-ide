import Foundation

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
      guard case .decoded(let backup) = try Self.decodeCanvas(at: layout.canvasBackupFile(id)) else { return (CanvasFile(), .new) }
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
    let file = layout.canvasFile(id)
    switch try Self.decodeCanvas(at: file) {
    case .decoded:
      if let data = FileManager.default.contents(atPath: file.path(percentEncoded: false)) {
        try? AtomicFile.write(data, to: layout.canvasBackupFile(id))
      }
    case .missing:
      try createFolderInsideProject(layout.plotFolder)
    case .corrupt:
      try setAside(file)
    }
    try writeCanvasFile(canvas, to: file)
  }

  private func writeCanvasFile(_ canvas: CanvasFile, to file: URL) throws {
    let encoder = JSONEncoder()
    // Fixed key order for clean diffs; not indented, since a large canvas is written often.
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    do {
      try AtomicFile.write(try encoder.encode(canvas), to: file)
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

  private static func decodeCanvas(at url: URL) throws -> CanvasRead {
    let path = url.path(percentEncoded: false)
    guard let data = FileManager.default.contents(atPath: path) else {
      if FileManager.default.fileExists(atPath: path) { throw ProjectError.unreadableCanvas(url) }
      return .missing
    }
    guard let header = try? JSONDecoder().decode(VersionHeader.self, from: data) else { return .corrupt }
    guard header.schemaVersion <= CanvasFile.currentSchemaVersion else {
      throw ProjectError.newerSchemaVersion(found: header.schemaVersion, supported: CanvasFile.currentSchemaVersion)
    }
    guard let canvas = try? JSONDecoder().decode(CanvasFile.self, from: data) else { return .corrupt }
    return .decoded(canvas)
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
