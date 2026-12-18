import Foundation
import NovelCore

/// The design window asking the writing window to show an episode (a card's episode link, decision 67).
/// A new token each time, so asking for the same episode again still reaches the writing window.
struct ManuscriptRequest: Equatable {
  let token = UUID()
  let episodeID: EpisodeID
}
