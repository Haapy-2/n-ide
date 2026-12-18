import NovelCore
import SwiftUI

/// The writing window's side of the design window link (decision 91): it switches to the episode a card link asks for,
/// and tells the design window which episode is open, for 따라가기. Kept out of `WorkspaceView` to keep its body type-checkable.
struct DesignWindowLink: ViewModifier {
  /// nil in the design window.
  let model: ProjectModel?
  let episodes: [EpisodeMeta]
  @Binding var selection: EpisodeID?
  @Binding var reveal: TextReveal?

  func body(content: Content) -> some View {
    content
      .onChange(of: model?.manuscriptRequest) {
        guard let id = model?.manuscriptRequest?.episodeID, episodes.contains(where: { $0.id == id }) else { return }
        selection = id
        reveal = .lastPlace(in: id)
      }
      .onChange(of: selection, initial: true) {
        if let model, let selection, model.writingEpisode != selection { model.writingEpisode = selection }
      }
  }
}
