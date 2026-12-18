import Foundation

/// Card → episode links (decision 40: stored at the card only; numbers and titles are read when shown). Links to an
/// episode that is gone stay in the file but aren't shown, so putting the episode back brings them back.
extension CanvasFile {
  public static let linkableKinds: Set<CanvasObject.Kind> = [.card]

  /// Links `episode` to the picked cards, or unlinks it when every picked card already has it (one menu check).
  public mutating func toggleEpisode(_ episode: EpisodeID, on ids: Set<CanvasObjectID>) {
    let picked = objects.indices.filter { ids.contains(objects[$0].id) && Self.linkableKinds.contains(objects[$0].kind) }
    let unlink = !picked.isEmpty && picked.allSatisfy { objects[$0].episodes.contains(episode) }
    for index in picked {
      if unlink {
        objects[index].episodes.removeAll { $0 == episode }
      } else if !objects[index].episodes.contains(episode) {
        objects[index].episodes.append(episode)
      }
    }
  }

  /// The cards linked to `episode`, back to front.
  public func cards(linkedTo episode: EpisodeID) -> [CanvasObjectID] {
    objects.filter { Self.linkableKinds.contains($0.kind) && $0.episodes.contains(episode) }.map(\.id)
  }

  /// The episodes every picked card links to, for menu checks.
  public func sharedEpisodes(of ids: Set<CanvasObjectID>) -> Set<EpisodeID> {
    let cards = objects.filter { ids.contains($0.id) && Self.linkableKinds.contains($0.kind) }
    guard let first = cards.first else { return [] }
    return cards.dropFirst().reduce(Set(first.episodes)) { $0.intersection($1.episodes) }
  }
}
