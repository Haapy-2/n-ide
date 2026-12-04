import SwiftUI

/// Design window (PLAN ch.20 #0, decision 59): one per project, opened with ⌘2, for materials and plots.
/// It lives only while that project's writing window is open: when the project leaves `OpenProjects` it closes itself.
struct DesignWindow: View {
  let url: URL
  @Environment(\.dismiss) private var dismiss

  private var model: ProjectModel? { OpenProjects.shared.model(at: url) }

  var body: some View {
    Text("자료와 플롯을 여기서 다룰 거예요. 지금은 집필 창 사이드바에서 열어 주세요.")
      .font(.system(size: 13))
      .foregroundStyle(.mutedInk)
      .padding(40)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .frame(minWidth: 560, minHeight: 420)
      .background(Color.paper)
      .navigationTitle(model?.project.title ?? url.deletingPathExtension().lastPathComponent)
      .navigationSubtitle("설계")
      .focusedSceneValue(\.projectWindowURL, url)
      .onChange(of: model == nil, initial: true) { _, isGone in
        if isGone { dismiss() }
      }
  }
}
