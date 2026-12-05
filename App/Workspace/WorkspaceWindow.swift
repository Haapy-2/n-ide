import NovelCore
import SwiftUI

/// One workspace window: opens the project folder in the background (recovering if needed), then shows the workspace once open.
struct WorkspaceWindow: View {
  let url: URL
  @Environment(\.openWindow) private var openWindow
  @State private var state: LoadState = .loading
  @State private var recoveryNotice: String?

  private enum LoadState {
    case loading
    case loaded(ProjectModel)
    case failed(String)
  }

  var body: some View {
    Group {
      switch state {
      case .loading:
        // The target is under 0.3 s, so just the paper shows briefly without a message.
        Color.paper.frame(minWidth: 720, minHeight: 480)
      case .loaded(let model):
        WorkspaceView(model: model)
      case .failed(let message):
        EmptyStateView(message: message, buttonTitle: "작품 전환…") { openWindow(id: AppScene.picker) }
          .padding(40)
          .frame(minWidth: 720, minHeight: 480)
          .background(Color.paper)
      }
    }
    .navigationTitle(url.deletingPathExtension().lastPathComponent)
    .focusedSceneValue(\.projectWindowURL, loadedModel == nil ? nil : url)
    .task(id: url) { await load() }
    // Closing the writing window closes its design window too (OpenProjects).
    .onDisappear {
      if let loadedModel { OpenProjects.shared.close(loadedModel, at: url) }
    }
    .alert("작품 정보를 복구했어요", isPresented: .constant(recoveryNotice != nil)) {
      Button("확인") { recoveryNotice = nil }
    } message: {
      Text(recoveryNotice ?? "")
    }
  }

  private var loadedModel: ProjectModel? {
    if case .loaded(let model) = state { model } else { nil }
  }

  private func load() async {
    let url = url
    do {
      // File reading and recovery off the main thread.
      var (project, recovery) = try await Task.detached { try ProjectStore(root: url).open() }.value
      RecentProjects.record(url: url, title: project.title, episodeCount: project.episodes.count)
      recoveryNotice = Self.notice(for: recovery)
      let backup = AppInfo.emergencyBackup
      if let backup { project = await EmergencyBackupRecovery.run(backup, project: project, root: url) }
      let model = ProjectModel(project: project, store: ProjectStore(root: url), backup: backup)
      state = .loaded(model)
      OpenProjects.shared.open(model, at: url)
      // Side by side is remembered with the project, so its design window comes back too (PLAN ch.20 #0).
      if ProjectWindowPlacement.shared.memory(for: url).isSideBySide { openWindow(id: AppScene.design, value: url) }
      let adopted = await model.adoptUnlistedEpisodes()
      if adopted > 0 {
        let found = "목록에 없던 회차 파일 \(adopted)개를 찾아 맨 끝에 \"되찾은 회차\"로 넣었어요. 본문은 그대로예요."
        recoveryNotice = [recoveryNotice, found].compactMap { $0 }.joined(separator: "\n\n")
      }
      let documents = await model.adoptUnlistedDocuments()
      if documents > 0 {
        let found = "목록에 없던 자료·플롯 파일 \(documents)개를 찾아 맨 끝에 \"되찾은 자료\"·\"되찾은 플롯\"으로 넣었어요. 내용은 그대로예요."
        recoveryNotice = [recoveryNotice, found].compactMap { $0 }.joined(separator: "\n\n")
      }
    } catch let error as ProjectError {
      state = .failed(error.userMessage)
    } catch {
      state = .failed(error.localizedDescription)
    }
  }

  private static func notice(for recovery: ProjectRecovery) -> String? {
    switch recovery {
    case .none:
      nil
    case .fromBackup:
      "project.json이 손상되어 직전 백업으로 되살렸어요. 손상된 파일은 작품 폴더에 project.json.broken-…으로 남겨 두었어요."
    case .rebuiltFromFiles:
      "project.json과 백업을 모두 읽을 수 없어 회차 파일로 목록을 다시 만들었어요. 본문은 그대로지만 회차 순서와 제목은 확인해 주세요."
    }
  }
}
