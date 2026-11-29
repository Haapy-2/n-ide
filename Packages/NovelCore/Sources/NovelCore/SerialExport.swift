import Foundation

/// What "연재용 내보내기" writes (PLAN ch.19 #5, decisions 36·57), decided without touching the disk:
///
/// ```
/// 연재_<작품>_12-14화/
///   012화 <제목>/
///     본문.txt     picture lines → [그림 1], [그림 2]
///     그림 1.jpg   in manuscript order
/// ```
/// Every picture line gets its own number, even the same picture twice in one episode (decision 57): sites upload one by one.
public enum SerialExport {
  public struct Episode: Sendable {
    /// 1-based, project order.
    public let number: Int
    public let title: String
    public let text: String

    public init(number: Int, title: String, text: String) {
      self.number = number
      self.title = title
      self.text = text
    }
  }

  public struct Picture: Equatable, Sendable {
    /// File in `images/`.
    public let source: String
    /// `그림 3.png`
    public let fileName: String
    /// HEIC turns into JPEG; everything else is copied as it is (decision 36).
    public let convertsToJPEG: Bool
  }

  public struct Folder: Equatable, Sendable {
    public let name: String
    public let body: String
    public let pictures: [Picture]
  }

  public struct Missing: Equatable, Sendable {
    public let episodeNumber: Int
    public let pictureNumber: Int
    /// File name in `images/`, or the path of a line pointing outside the project.
    public let source: String
    /// The line points outside the project (G4). Its picture is never copied in, just like a missing file.
    public let isOutside: Bool

    /// `3화 그림 2` (no particle after it: `그림 1을` / `그림 2를` depends on how the number is read)
    public var label: String { "\(episodeNumber)화 그림 \(pictureNumber)" + (isOutside ? " (작품 밖 그림)" : "") }
  }

  public struct Plan: Equatable, Sendable {
    public let rootName: String
    public let folders: [Folder]
    /// Lines whose file isn't in `images/`, or that point outside the project. They keep their `[그림 N]` so later numbers
    /// don't shift; only the file is left out.
    public let missing: [Missing]
  }

  public static let bodyFileName = "본문.txt"

  /// `existing` = file names in `images/`. `totalEpisodes` sets the number width (`012화` up to 999, `0012화` beyond).
  /// Every line the editor shows as a picture gets a number, outside ones too: left as markdown they would be pasted onto the site.
  public static func plan(
    projectTitle: String, episodes: [Episode], totalEpisodes: Int, existing: Set<String>
  ) -> Plan {
    let width = max(3, String(max(totalEpisodes, episodes.map(\.number).max() ?? 0)).count)
    var missing: [Missing] = []
    let files = ImageUsage.FileNames(existing)
    let folders = episodes.map { episode in
      let occurrences = ImageLine.mayContainImageLine(episode.text) ? ImageLine.occurrences(in: episode.text) : []
      var body = episode.text as NSString
      var pictures: [Picture] = []
      for (index, occurrence) in occurrences.enumerated() {
        let number = index + 1
        switch occurrence.line.source {
        case .project(let name):
          guard let file = files.match(name) else {
            missing.append(Missing(episodeNumber: episode.number, pictureNumber: number, source: name, isOutside: false))
            continue
          }
          let ext = (file as NSString).pathExtension.lowercased()
          let converts = ext == "heic" || ext == "heif"
          let suffix = converts ? ".jpg" : ext.isEmpty ? "" : ".\(ext)"
          pictures.append(Picture(source: file, fileName: "그림 \(number)\(suffix)", convertsToJPEG: converts))
        case .outside(let path):
          missing.append(Missing(episodeNumber: episode.number, pictureNumber: number, source: path, isOutside: true))
        }
      }
      // Back to front, so earlier ranges stay valid.
      for (index, occurrence) in occurrences.enumerated().reversed() {
        body = body.replacingCharacters(in: occurrence.range, with: "[그림 \(index + 1)]") as NSString
      }
      return Folder(
        name: folderName(number: episode.number, title: episode.title, width: width),
        body: (body as String).replacingOccurrences(of: "\r\n", with: "\n"),
        pictures: pictures)
    }
    return Plan(rootName: rootName(projectTitle: projectTitle, numbers: episodes.map(\.number)), folders: folders, missing: missing)
  }

  /// `012화 제목`, or `012화` when the title adds nothing.
  static func folderName(number: Int, title: String, width: Int) -> String {
    let digits = String(number)
    let label = String(repeating: "0", count: max(0, width - digits.count)) + digits + "화"
    let clean = safeName(extraTitle(number: number, title: title) ?? "", limit: 80, maxBytes: 240)
    return clean.isEmpty ? label : "\(label) \(clean)"
  }

  /// The title beside the number, or nil when it is empty or just repeats it (`1화` titled "1화" would read `1화 1화`).
  public static func extraTitle(number: Int, title: String) -> String? {
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty || trimmed == "\(number)화" ? nil : trimmed
  }

  /// `연재_작품_12-14화`, `연재_작품_12화` for one episode.
  static func rootName(projectTitle: String, numbers: [Int]) -> String {
    let title = safeName(projectTitle, limit: 60, maxBytes: 180)
    let range: String
    if let first = numbers.min(), let last = numbers.max() {
      range = first == last ? "\(first)화" : "\(first)-\(last)화"
    } else {
      range = ""
    }
    return ["연재", title.isEmpty ? nil : title, range.isEmpty ? nil : range].compactMap { $0 }.joined(separator: "_")
  }

  /// A name Finder, zip and Windows all accept: no `/ \ : * ? " < > |` or control characters, no leading dot, not too long.
  /// The disk's limit is 255 UTF-8 bytes, not characters: one emoji can be 25 bytes, so `maxBytes` caps it too
  /// (the default leaves room for a `0012화 ` folder number).
  static func safeName(_ text: String, limit: Int, maxBytes: Int = 240) -> String {
    let banned = Set("/\\:*?\"<>|")
    let replaced = String(text.precomposedStringWithCanonicalMapping.map { banned.contains($0) || $0.isNewline ? " " : $0 })
      .filter { !($0.unicodeScalars.first.map(CharacterSet.controlCharacters.contains) ?? false) }
    var clean = replaced.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    while clean.hasPrefix(".") { clean.removeFirst() }
    var cut = ""
    var bytes = 0
    for character in clean.prefix(limit) {
      bytes += character.utf8.count
      guard bytes <= maxBytes else { break }
      cut.append(character)
    }
    clean = cut.trimmingCharacters(in: .whitespaces)
    while clean.hasSuffix(".") { clean.removeLast() }
    return clean
  }

  /// `name`, then `name 2`, `name 3`… (before the extension) until it isn't in `taken`.
  public static func uniqueName(_ name: String, pathExtension: String? = nil, taken: Set<String>) -> String {
    func full(_ base: String) -> String { pathExtension.map { "\(base).\($0)" } ?? base }
    guard taken.contains(full(name)) else { return full(name) }
    var number = 2
    while taken.contains(full("\(name) \(number)")) { number += 1 }
    return full("\(name) \(number)")
  }
}
