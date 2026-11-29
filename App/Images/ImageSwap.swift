import Foundation
import NovelCore

/// `다른 그림으로 바꾸기` (decision 55): every line pointing at one picture file is pointed at another, in every episode.
/// Rides the same per-episode rewrite as replace all (snapshot first, conditional write, open episode edited in the editor last),
/// because picture lines are left out of text search and replace. Undo is the same swap the other way.
@MainActor
enum ImageSwap {
  struct Report {
    /// Episodes changed, in project order
    var episodes: [EpisodeID] = []
    var count = 0
    /// Conflicts, failed snapshots, files that kept changing, unreadable bodies
    var skipped = 0
  }

  /// `candidates` are the episodes the picture index says use `old`; the open episode is always checked too.
  static func run(
    from old: String, to new: String, in candidates: [EpisodeID], memo: String, model: ProjectModel
  ) async -> Report {
    let autosaver = model.autosaver
    autosaver.beginBulkRewrite()
    defer { autosaver.endBulkRewrite() }
    let job = rewrite(from: old, to: new, memo: memo, date: Date())
    let open = autosaver.episodeID
    var ids = candidates.filter { $0 != open }
    if let open { ids.append(open) }
    var report = Report()
    for id in ids where model.episodes.contains(where: { $0.id == id }) {
      switch await autosaver.rewrite(id, job) {
      case .done(let count, _, let characters, _):
        report.episodes.append(id)
        report.count += count
        if let characters { model.recordCount(characters, for: id) }
      case .nothing:
        break
      case .conflict, .snapshotFailed, .keptChanging, .unreadable:
        report.skipped += 1
      }
    }
    let order = Dictionary(uniqueKeysWithValues: model.episodes.enumerated().map { ($1.id, $0) })
    report.episodes.sort { order[$0, default: 0] < order[$1, default: 0] }
    return report
  }

  static func rewrite(from old: String, to new: String, memo: String, date: Date) -> EpisodeAutosaver.Rewrite {
    let line = ImageLine.markdown(fileName: new)
    return EpisodeAutosaver.Rewrite(
      changes: { text in
        (ImageUsage.occurrences(in: text).filter { $0.fileName == old }.map { TextChange(range: $0.range, text: line) }, 0)
      },
      beforeKind: .replace, beforeMemo: { count, _ in "\(memo) · 바꾸기 전 · \(count)곳" }, afterMemo: nil, date: date,
      actionName: "그림 바꾸기")
  }
}
