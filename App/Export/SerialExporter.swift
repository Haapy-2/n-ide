import Foundation
import ImageIO
import NovelCore
import UniformTypeIdentifiers

/// Writes a `SerialExport.Plan` (PLAN ch.19 #5). Everything is built in a work folder first and moved into place in one step,
/// so the destination never holds a half-written export. The project is only read. Zip goes through `ZipWriter`, not
/// `NSFileCoordinator(.forUploading)`: the system zip leaves the UTF-8 name flag off and Windows garbles Korean names.
enum SerialExporter {
  nonisolated enum Format: String, CaseIterable, Identifiable {
    case folder
    case zip
    var id: Self { self }
    var title: String { self == .folder ? "폴더" : "zip" }
  }

  nonisolated enum Failure: Error {
    case picture(String)
    case write(Error)

    var notice: String {
      switch self {
      case .picture(let name): "그림을 읽지 못해서 내보내지 않았어요 (\(name))"
      case .write(let error): "내보내지 못했어요. \(error.localizedDescription)"
      }
    }
  }

  /// Returns the folder or zip it made in `destination`. `workFolder` is for tests (default: a temporary folder on the same volume).
  nonisolated static func write(
    _ plan: SerialExport.Plan, layout: ProjectLayout, to destination: URL, format: Format, workFolder: URL? = nil
  ) throws(Failure) -> URL {
    let manager = FileManager.default
    let work: URL
    do {
      work = try workFolder ?? manager.url(
        for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: destination, create: true)
    } catch {
      throw .write(error)
    }
    defer { try? manager.removeItem(at: work) }
    let root = work.appending(path: plan.rootName, directoryHint: .isDirectory)
    do {
      try manager.createDirectory(at: root, withIntermediateDirectories: true)
      for folder in plan.folders {
        let directory = root.appending(path: folder.name, directoryHint: .isDirectory)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        try Data(folder.body.utf8).write(to: directory.appending(path: SerialExport.bodyFileName))
        for picture in folder.pictures {
          try copy(picture, from: layout.imageFile(named: picture.source), to: directory.appending(path: picture.fileName))
        }
      }
    } catch let failure as Failure {
      throw failure
    } catch {
      throw .write(error)
    }
    let taken = Set((try? manager.contentsOfDirectory(atPath: destination.path(percentEncoded: false))) ?? [])
    do {
      switch format {
      case .folder:
        let final = destination.appending(path: SerialExport.uniqueName(plan.rootName, taken: taken))
        try manager.moveItem(at: root, to: final)
        return final
      case .zip:
        let zip = work.appending(path: "\(plan.rootName).zip")
        try zipFolder(root, plan: plan, into: zip)
        let final = destination.appending(path: SerialExport.uniqueName(plan.rootName, pathExtension: "zip", taken: taken))
        try manager.moveItem(at: zip, to: final)
        return final
      }
    } catch {
      throw .write(error)
    }
  }

  nonisolated private static func copy(_ picture: SerialExport.Picture, from source: URL, to target: URL) throws {
    guard picture.convertsToJPEG else {
      do {
        try FileManager.default.copyItem(at: source, to: target)
      } catch {
        throw Failure.picture(picture.fileName)
      }
      return
    }
    // Copying from the source keeps orientation and metadata, as the original upload would.
    guard let image = CGImageSourceCreateWithURL(source as CFURL, nil),
      let output = CGImageDestinationCreateWithURL(target as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw Failure.picture(picture.fileName) }
    CGImageDestinationAddImageFromSource(
      output, image, 0, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
    guard CGImageDestinationFinalize(output) else { throw Failure.picture(picture.fileName) }
  }

  /// Entries in the work folder's order: root, then each episode folder, its body and its pictures.
  nonisolated private static func zipFolder(_ root: URL, plan: SerialExport.Plan, into zip: URL) throws {
    var entries = [ZipWriter.Entry(path: plan.rootName, source: nil)]
    for folder in plan.folders {
      let base = "\(plan.rootName)/\(folder.name)"
      let directory = root.appending(path: folder.name, directoryHint: .isDirectory)
      entries.append(.init(path: base, source: nil))
      entries.append(.init(path: "\(base)/\(SerialExport.bodyFileName)", source: directory.appending(path: SerialExport.bodyFileName)))
      entries += folder.pictures.map { .init(path: "\(base)/\($0.fileName)", source: directory.appending(path: $0.fileName)) }
    }
    try ZipWriter.write(entries, to: zip)
  }
}
