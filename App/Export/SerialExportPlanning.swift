import Foundation
import NovelCore

extension ProjectModel {
  enum SerialExportPlanError: LocalizedError {
    case unreadable(Int)

    var errorDescription: String? {
      switch self {
      case .unreadable(let number): "\(number)화를 읽지 못해서 내보내지 않았어요."
      }
    }
  }

  /// Plan for episodes `numbers` (1-based, project order). Unsaved text wins over the file; read off the main thread.
  func serialExportPlan(numbers: ClosedRange<Int>) async throws -> SerialExport.Plan {
    let store = store
    let texts = autosaver.searchTexts()
    let all = project.episodes
    let picked = numbers.clamped(to: 1...max(all.count, 1)).compactMap { number in
      all.indices.contains(number - 1) ? (number, all[number - 1]) : nil
    }
    let title = project.title
    return try await Task.detached(priority: .userInitiated) {
      var episodes: [SerialExport.Episode] = []
      for (number, meta) in picked {
        let text: String
        if let live = texts[meta.id] {
          text = live
        } else if FileManager.default.fileExists(atPath: store.layout.episodeFile(meta.id).path(percentEncoded: false)) {
          guard let read = try? store.readEpisode(meta.id) else { throw SerialExportPlanError.unreadable(number) }
          text = read
        } else {
          text = ""
        }
        episodes.append(.init(number: number, title: meta.title, text: text))
      }
      let existing = Set(store.imageFiles().map(\.fileName))
      return SerialExport.plan(projectTitle: title, episodes: episodes, totalEpisodes: all.count, existing: existing)
    }.value
  }
}
