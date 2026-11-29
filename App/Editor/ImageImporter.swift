import AppKit
import ImageIO
import NovelCore
import UniformTypeIdentifiers

/// Where an image to insert comes from: a file (open panel, Finder drop, copied file) or picture data (copied image, screenshot).
nonisolated enum ImageSource: Sendable {
  case file(URL)
  case data(Data)
  /// A picture already in the project's `images/` (picture panel drag): only a line goes in, nothing is copied.
  case projectFile(String)

  var originalName: String {
    switch self {
    case .file(let url): url.lastPathComponent
    case .data, .projectFile: ""
    }
  }
}

/// Turns an image source into a file in the project's `images/` (PLAN ch.19 #1, G16). PNG, JPEG and HEIC are copied byte for byte;
/// anything else ImageIO reads (PSD, WebP, TIFF, BMP, the first frame of a GIF) is written as PNG. Runs off the main thread.
enum ImageImporter {
  nonisolated struct Imported: Sendable {
    let fileName: String
    /// nil for a picture that was already in the project (its name is already in `project.json`, or it has none to give).
    let meta: ImageMeta?
  }

  nonisolated enum Failure: Error {
    /// Not an image ImageIO can read, or an iCloud file not downloaded yet.
    case unreadable
    case writeFailed(String)
    /// A panel row from another project's window: its file isn't in this project, and the line would show broken.
    case notInProject
  }

  nonisolated static func write(_ source: ImageSource, to store: ProjectStore) throws(Failure) -> Imported {
    if let fileName = existingFileName(source, in: store) { return Imported(fileName: fileName, meta: nil) }
    let data: Data
    switch source {
    case .projectFile:
      throw .notInProject
    case .file(let url):
      guard let contents = try? Data(contentsOf: url, options: .mappedIfSafe) else { throw .unreadable }
      data = contents
    case .data(let contents):
      data = contents
    }
    let (bytes, fileExtension) = try storable(data)
    do {
      let fileName = try store.addImage(bytes, fileExtension: fileExtension)
      let meta = ImageMeta(id: ImageID(fileName: fileName), name: ImageMeta.name(fromOriginalFileName: source.originalName))
      return Imported(fileName: fileName, meta: meta)
    } catch let error as ProjectError {
      throw .writeFailed(error.userMessage)
    } catch {
      throw .writeFailed(error.localizedDescription)
    }
  }

  /// The file name when the source is already inside this project's `images/`, so it isn't copied a second time.
  nonisolated private static func existingFileName(_ source: ImageSource, in store: ProjectStore) -> String? {
    switch source {
    case .projectFile(let name):
      guard ImageLine.parse(ImageLine.markdown(fileName: name))?.source == .project(fileName: name),
        FileManager.default.fileExists(atPath: store.layout.imageFile(named: name).path(percentEncoded: false))
      else { return nil }
      return name
    case .file(let url):
      let folder = store.layout.imagesFolder.resolvingSymlinksInPath().path(percentEncoded: false)
      let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().path(percentEncoded: false)
      guard trimmedSlash(folder) == trimmedSlash(parent) else { return nil }
      return url.lastPathComponent
    case .data:
      return nil
    }
  }

  nonisolated private static func trimmedSlash(_ path: String) -> String {
    path.hasSuffix("/") ? String(path.dropLast()) : path
  }

  nonisolated private static func storable(_ data: Data) throws(Failure) -> (Data, String) {
    let options = [kCGImageSourceShouldCache: false] as CFDictionary
    guard let source = CGImageSourceCreateWithData(data as CFData, options), CGImageSourceGetCount(source) > 0,
      let type = CGImageSourceGetType(source) as String?,
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
      properties[kCGImagePropertyPixelWidth] != nil
    else { throw .unreadable }
    if let kept = ImageImport.storedExtension(forTypeIdentifier: type) { return (data, kept) }
    let output = NSMutableData()
    // Copying from the source keeps metadata such as EXIF orientation, so the PNG shows the same way up.
    guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else {
      throw .unreadable
    }
    CGImageDestinationAddImageFromSource(destination, source, 0, nil)
    guard CGImageDestinationFinalize(destination) else { throw .unreadable }
    return (output as Data, "png")
  }

  /// One notice for the pictures that couldn't be added, or nil when all went in.
  static func failureNotice(_ results: [Result<Imported, Failure>]) -> String? {
    let failures = results.compactMap { result -> ImageImporter.Failure? in
      if case .failure(let failure) = result { return failure }
      return nil
    }
    guard let first = failures.first else { return nil }
    let some = failures.count < results.count ? "그림 \(failures.count)개는 " : "그림을 "
    switch first {
    case .unreadable: return some + "읽지 못해 넣지 않았어요. 그림 파일이 아니거나 iCloud에서 아직 내려받지 않았을 수 있어요."
    case .writeFailed(let reason): return some + "작품 폴더에 저장하지 못했어요. \(reason)"
    case .notInProject: return some + "넣지 않았어요. 이 작품에 없는 그림이에요. 다른 작품의 그림은 Finder에서 끌어 와 주세요."
    }
  }

  // MARK: - Pasteboard

  /// Picture data types the editor accepts besides files.
  static let pictureTypes: [NSPasteboard.PasteboardType] = [.png, .tiff]

  /// Images on a pasteboard, or nil when it should paste or drop as text. Files win over picture data, because Finder puts the
  /// file's icon next to the file. Picture data counts only without text: apps that copy text often add a rendered picture of it.
  static func sources(on pasteboard: NSPasteboard) -> [ImageSource]? {
    let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
    if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL], !urls.isEmpty {
      let images = urls.filter(isImageFile)
      return images.isEmpty ? nil : images.map(ImageSource.file)
    }
    guard pasteboard.string(forType: .string) == nil else { return nil }
    for type in pictureTypes {
      if let data = pasteboard.data(forType: type) { return [.data(data)] }
    }
    return nil
  }

  /// A dragged text that is exactly one project picture line (a picture panel row): that picture, with no copy.
  /// The panel drags text rather than the file so Finder and the Trash can never take a picture the manuscript uses.
  static func projectPicture(on pasteboard: NSPasteboard) -> ImageSource? {
    guard let text = pasteboard.string(forType: .string), !text.contains("\n"),
      case .project(let name)? = ImageLine.parse(text)?.source
    else { return nil }
    return .projectFile(name)
  }

  static func isImageFile(_ url: URL) -> Bool {
    (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType?.conforms(to: .image) == true
  }
}
