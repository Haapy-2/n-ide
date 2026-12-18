import NovelCore

/// How cards show their episode links (decision 40, decision 91): one link reads "22화 제목", several read "3화", "5화",
/// numbered by the episode's place in the project, in episode order. Links to episodes that are gone are skipped, not removed.
struct CanvasEpisodeLinks: Equatable {
  /// Episodes in order with their sentence names, for the 회차 잇기 menus.
  let choices: [Choice]
  private let numbers: [EpisodeID: Int]

  struct Choice: Equatable {
    let id: EpisodeID
    let name: String
  }

  init(_ episodes: [EpisodeMeta] = []) {
    choices = episodes.enumerated().map { Choice(id: $1.id, name: EpisodeLabel.text(number: $0 + 1, title: $1.title)) }
    numbers = Dictionary(episodes.enumerated().map { ($1.id, $0 + 1) }, uniquingKeysWith: { first, _ in first })
  }

  func links(of object: CanvasObject) -> [(id: EpisodeID, label: String)] {
    guard CanvasFile.linkableKinds.contains(object.kind) else { return [] }
    var seen: Set<EpisodeID> = []
    let found: [(EpisodeID, Int)] = object.episodes.compactMap { id in
      guard seen.insert(id).inserted, let number = numbers[id] else { return nil }
      return (id, number)
    }
    let sorted = found.sorted { $0.1 < $1.1 }
    if sorted.count == 1, let only = sorted.first {
      return [(only.0, choices[only.1 - 1].name)]
    }
    return sorted.map { ($0.0, "\($0.1)화") }
  }

  func labels(of object: CanvasObject) -> [String] { links(of: object).map(\.label) }
}
