import Foundation

/// Which project pictures each episode uses, and the picture panel rows built from it (PLAN ch.19 #8, decisions 52·53).
/// Order and "used in" come from the manuscript, counted the same way as export's `그림 N`, so the panel never disagrees with it.
public enum ImageUsage {
  /// One project-picture line in a body.
  public struct Occurrence: Equatable, Sendable {
    public let fileName: String
    /// Paragraph range excluding the newline (UTF-16)
    public let range: NSRange
    /// The line as written, so going there can check it is still the same line.
    public let line: String

    public init(fileName: String, range: NSRange, line: String) {
      self.fileName = fileName
      self.range = range
      self.line = line
    }
  }

  /// A file inside `images/`.
  public struct ImageFile: Equatable, Sendable {
    public let fileName: String
    public let added: Date?

    public init(fileName: String, added: Date? = nil) {
      self.fileName = fileName
      self.added = added
    }
  }

  public struct FirstUse: Equatable, Sendable {
    public let episodeID: EpisodeID
    public let occurrence: Occurrence
  }

  public struct Row: Equatable, Sendable, Identifiable {
    public var id: String { fileName }
    public let fileName: String
    public let name: String
    /// A line points at it but the file isn't in `images/` (G1).
    public let isMissing: Bool
    /// In `images/` but not in `project.json` (decision 25 style): named from the file.
    public let isRecovered: Bool
    /// Episode numbers (1-based, project order) that use it, ascending.
    public let episodeNumbers: [Int]
    public let firstUse: FirstUse?

    public var usageLabel: String { ImageUsage.label(episodeNumbers: episodeNumbers) }
  }

  /// Project-picture lines of one body, top to bottom. A body without `![](` is never split into lines.
  public static func occurrences(in text: String) -> [Occurrence] {
    guard ImageLine.mayContainImageLine(text) else { return [] }
    let source = text as NSString
    return ImageLine.occurrences(in: text).compactMap { found in
      guard case .project(let name) = found.line.source else { return nil }
      return Occurrence(fileName: name, range: found.range, line: source.substring(with: found.range))
    }
  }

  /// From the editor's live index of the open episode.
  public static func occurrences(in index: ImageLineIndex, text: NSString) -> [Occurrence] {
    index.entries.compactMap { entry in
      guard case .project(let name) = entry.line.source, NSMaxRange(entry.range) <= text.length else { return nil }
      return Occurrence(fileName: name, range: entry.range, line: text.substring(with: entry.range))
    }
  }

  /// `—` unused, `2화` one episode, `3화 외 1` several (first episode + how many others).
  public static func label(episodeNumbers: [Int]) -> String {
    guard let first = episodeNumbers.first else { return "—" }
    return episodeNumbers.count == 1 ? "\(first)화" : "\(first)화 외 \(episodeNumbers.count - 1)"
  }

  /// Panel rows: pictures in order of first appearance (episode order, then top to bottom), then unused ones by name.
  /// Episodes not in `episodes` (trashed) don't count. A name in `project.json` without a file or a line isn't shown.
  public static func rows(
    episodes: [EpisodeID], uses: [EpisodeID: [Occurrence]], files: [ImageFile], names: [ImageMeta],
    calendar: Calendar = .current
  ) -> [Row] {
    let nameByID = Dictionary(names.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    let fileByName = Dictionary(files.map { ($0.fileName, $0) }, uniquingKeysWith: { first, _ in first })
    var order: [String] = []
    var numbers: [String: [Int]] = [:]
    var firsts: [String: FirstUse] = [:]
    for (index, id) in episodes.enumerated() {
      for occurrence in uses[id] ?? [] {
        let name = occurrence.fileName
        if firsts[name] == nil {
          firsts[name] = FirstUse(episodeID: id, occurrence: occurrence)
          order.append(name)
        }
        if numbers[name]?.last != index + 1 { numbers[name, default: []].append(index + 1) }
      }
    }
    func row(_ fileName: String) -> Row {
      let known = nameByID[ImageID(fileName: fileName)]
      let file = fileByName[fileName]
      return Row(
        fileName: fileName,
        name: known ?? recoveredName(fileName, added: file?.added, calendar: calendar),
        isMissing: file == nil,
        isRecovered: known == nil && file != nil,
        episodeNumbers: numbers[fileName] ?? [],
        firstUse: firsts[fileName])
    }
    let used = order.map(row)
    let unused = files.map(\.fileName).filter { firsts[$0] == nil }.map(row)
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    return used + unused
  }

  /// The name the writer sees: from `project.json`, or for a picture without one, the same fallback the panel shows.
  public static func displayName(
    fileName: String, names: [ImageMeta], added: Date?, calendar: Calendar = .current
  ) -> String {
    names.first { $0.id == ImageID(fileName: fileName) }?.name ?? recoveredName(fileName, added: added, calendar: calendar)
  }

  /// A file the writer put in `images/` keeps its own name. An app-made UUID name means `project.json` lost it,
  /// so "그림 + 추가한 날짜" reads better than a UUID (PLAN ch.19 #8).
  static func recoveredName(_ fileName: String, added: Date?, calendar: Calendar) -> String {
    let base = (fileName as NSString).deletingPathExtension
    guard UUID(uuidString: base) != nil else { return ImageMeta.name(fromOriginalFileName: fileName) }
    guard let added else { return "그림" }
    let parts = calendar.dateComponents([.month, .day], from: added)
    return "그림 \(parts.month ?? 0)월 \(parts.day ?? 0)일"
  }
}

extension ProjectStore {
  /// Picture files in `images/` (hidden files and folders skipped). Empty when the folder doesn't exist.
  public func imageFiles() -> [ImageUsage.ImageFile] {
    let keys: [URLResourceKey] = [.isRegularFileKey, .creationDateKey]
    guard let urls = try? FileManager.default.contentsOfDirectory(
      at: layout.imagesFolder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
    else { return [] }
    return urls.compactMap { url in
      let values = try? url.resourceValues(forKeys: Set(keys))
      guard values?.isRegularFile == true else { return nil }
      return ImageUsage.ImageFile(fileName: url.lastPathComponent, added: values?.creationDate)
    }
  }
}
