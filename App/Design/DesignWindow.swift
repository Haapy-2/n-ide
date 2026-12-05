import SwiftUI

/// Design window (PLAN ch.20 #0, decision 59): one per project, opened with ⌘2, for materials and plots.
/// It lives only while that project's writing window is open: when the project leaves `OpenProjects` it closes itself,
/// and its document saves finish on the way out (`WorkspaceView` onDisappear).
struct DesignWindow: View {
  let url: URL
  @Environment(\.dismiss) private var dismiss

  private var model: ProjectModel? { OpenProjects.shared.model(at: url) }

  var body: some View {
    Group {
      if let model {
        WorkspaceView(model: model, role: .design)
      } else {
        Color.paper.frame(minWidth: 720, minHeight: 480)
      }
    }
    .focusedSceneValue(\.projectWindowURL, url)
    .onChange(of: model == nil, initial: true) { _, isGone in
      if isGone { dismiss() }
    }
  }
}
