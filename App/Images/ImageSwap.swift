import Foundation
import NovelCore
import Synchronization

/// `다른 그림으로 바꾸기` (decision 55): every line pointing at one picture file is pointed at another, in every episode.
/// Rides the same per-episode rewrite as replace all (snapshot first, conditional write, open episode edited in the editor last),
/// because picture lines are left out of text search and replace. Undo is the same swap the other way, limited to the lines it changed.
@MainActor
enum ImageSwap {
  /// Per episode, which lines were changed: positions among the lines pointing at either picture, top to bottom.
  /// A swap keeps that count, so the same positions name the same lines before and after, and pictures added elsewhere don't shift them.
  typealias Lines = [EpisodeID: [Int]]

  struct Report {
    /// Episodes changed, in project order
    var episodes: [EpisodeID] = []
    var changed: Lines = [:]
    var count = 0
    /// Conflicts, failed snapshots, files that kept changing, unreadable bodies
    var skipped = 0
  }

  /// `candidates` are the episodes the picture index says use `old`; the open episode is always checked too.
  /// With `only`, just those lines change (undo and redo) and only its episodes are visited.
  static func run(
    from old: String, to new: String, in candidates: [EpisodeID], only: Lines? = nil, memo: String, model: ProjectModel
  ) async -> Report {
    let autosaver = model.autosaver
    autosaver.beginBulkRewrite()
    defer { autosaver.endBulkRewrite() }
    let date = Date()
    let store = model.store
    let disk = await Task.detached(priority: .userInitiated) { ImageUsage.FileNames(store.imageFiles().map(\.fileName)) }.value
    let open = autosaver.episodeID
    var ids = (only.map { Array($0.keys) } ?? candidates).filter { $0 != open }
    if let open, only == nil || only?[open] != nil { ids.append(open) }
    var report = Report()
    for id in ids where model.episodes.contains(where: { $0.id == id }) {
      let picked = Picked()
      let job = rewrite(from: old, to: new, only: only?[id], memo: memo, date: date, picked: picked, disk: disk)
      switch await autosaver.rewrite(id, job) {
      case .done(let count, _, let characters, _):
        report.episodes.append(id)
        report.changed[id] = picked.positions.withLock { $0 }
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

  /// The positions the last computed changes touched. The rewrite may recompute (text changed meanwhile); the last one is what's applied.
  nonisolated final class Picked: Sendable {
    let positions = Mutex<[Int]>([])
  }

  /// Lines are matched to files the way the disk does (`disk`), so a hand-written `Cat.PNG` line showing `cat.png` is swapped too.
  static func rewrite(
    from old: String, to new: String, only: [Int]?, memo: String, date: Date, picked: Picked,
    disk: ImageUsage.FileNames
  ) -> EpisodeAutosaver.Rewrite {
    let line = ImageLine.markdown(fileName: new)
    let allowed = only.map(Set.init)
    let from = disk.match(old) ?? old
    let to = disk.match(new) ?? new
    return EpisodeAutosaver.Rewrite(
      changes: { text in
        let pair = ImageUsage.occurrences(in: text).filter { [from, to].contains(disk.match($0.fileName) ?? $0.fileName) }
        let positions = pair.indices.filter {
          (disk.match(pair[$0].fileName) ?? pair[$0].fileName) == from && allowed?.contains($0) != false
        }
        picked.positions.withLock { $0 = positions }
        return (positions.map { TextChange(range: pair[$0].range, text: line) }, 0)
      },
      beforeKind: .replace, beforeMemo: { count, _ in "\(memo) · 바꾸기 전 · \(count)곳" }, afterMemo: nil, date: date,
      actionName: "그림 바꾸기")
  }
}
