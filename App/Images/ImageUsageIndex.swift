import Foundation
import NovelCore
import Observation

/// Which pictures each episode uses, for the picture panel (PLAN ch.19 #8). Runs only while the panel is open:
/// opening reads every body off the main thread once, then the open episode follows the editor's own image line index
/// (no extra work per keystroke), and returning to the window reads again for edits made outside.
@MainActor
@Observable
final class ImageUsageIndex {
  private(set) var rows: [ImageUsage.Row] = []
  /// Bodies are being read for the first time since the panel opened.
  private(set) var isScanning = false

  @ObservationIgnored private let store: ProjectStore
  @ObservationIgnored private var uses: [EpisodeID: [ImageUsage.Occurrence]] = [:]
  @ObservationIgnored private var files: [ImageUsage.ImageFile] = []
  @ObservationIgnored private var episodes: [EpisodeID] = []
  @ObservationIgnored private var names: [ImageMeta] = []
  @ObservationIgnored private var isActive = false
  @ObservationIgnored private var scan: Task<Void, Never>?
  /// Episodes the editor reported during a scan. The scan read their text earlier, so the editor's value wins.
  @ObservationIgnored private var liveDuringScan: Set<EpisodeID> = []

  init(store: ProjectStore) {
    self.store = store
  }

  /// Panel opened. `texts` overrides files for episodes whose newest text isn't on disk yet (`EpisodeAutosaver.searchTexts`).
  func activate(episodes: [EpisodeID], names: [ImageMeta], texts: [EpisodeID: String]) {
    isActive = true
    self.episodes = episodes
    self.names = names
    rescan(texts: texts)
  }

  /// Panel closed: drop everything so a closed panel costs nothing.
  func deactivate() {
    isActive = false
    scan?.cancel()
    scan = nil
    isScanning = false
    uses = [:]
    files = []
    rows = []
  }

  func rescan(texts: [EpisodeID: String]) {
    guard isActive else { return }
    scan?.cancel()
    liveDuringScan = []
    isScanning = rows.isEmpty
    let store = store
    let ids = episodes
    scan = Task {
      let job = Task.detached(priority: .utility) { () -> ([EpisodeID: [ImageUsage.Occurrence]], [ImageUsage.ImageFile])? in
        var found: [EpisodeID: [ImageUsage.Occurrence]] = [:]
        for id in ids {
          if Task.isCancelled { return nil }
          // An unreadable body keeps no entry; the panel then shows the picture as unused rather than failing.
          guard let text = texts[id] ?? (try? store.readEpisode(id)) else { continue }
          let occurrences = ImageUsage.occurrences(in: text)
          if !occurrences.isEmpty { found[id] = occurrences }
        }
        return (found, store.imageFiles())
      }
      let result = await withTaskCancellationHandler { await job.value } onCancel: { job.cancel() }
      guard !Task.isCancelled, let (found, files) = result else { return }
      var merged = found
      for id in liveDuringScan { merged[id] = uses[id] }
      uses = merged
      self.files = files
      isScanning = false
      scan = nil
      rebuildRows()
    }
  }

  /// The editor's image lines for the open episode changed (or a new episode loaded).
  func update(_ id: EpisodeID, occurrences: [ImageUsage.Occurrence]) {
    guard isActive else { return }
    if scan != nil { liveDuringScan.insert(id) }
    guard (uses[id] ?? []) != occurrences else { return }
    uses[id] = occurrences.isEmpty ? nil : occurrences
    rebuildRows()
  }

  /// Files were added to `images/` by this app.
  func refreshFiles() {
    guard isActive else { return }
    let store = store
    Task {
      let files = await Task.detached(priority: .utility) { store.imageFiles() }.value
      guard isActive else { return }
      self.files = files
      rebuildRows()
    }
  }

  func listChanged(episodes: [EpisodeID], names: [ImageMeta]) {
    guard episodes != self.episodes || names != self.names else { return }
    self.episodes = episodes
    self.names = names
    guard isActive else { return }
    rebuildRows()
  }

  /// One place a picture is used, for the `쓰인 곳` submenu.
  struct Use: Identifiable {
    let id = UUID()
    let episodeID: EpisodeID
    /// Episode number in project order (1-based)
    let number: Int
    /// Which of this picture's lines in that episode (1-based); 1 when it appears once.
    let ordinal: Int
    let occurrence: ImageUsage.Occurrence
  }

  /// Every line using `fileName`, in episode order then top to bottom. Lines land on files the way the disk matches them,
  /// so a `Cat.PNG` line counts as a use of `cat.png` (the swap then changes it too).
  func uses(of fileName: String) -> [Use] {
    let disk = ImageUsage.FileNames(files.map(\.fileName))
    let target = disk.match(fileName) ?? fileName
    var found: [Use] = []
    for (index, id) in episodes.enumerated() {
      var ordinal = 0
      for occurrence in uses[id] ?? [] where (disk.match(occurrence.fileName) ?? occurrence.fileName) == target {
        ordinal += 1
        found.append(Use(episodeID: id, number: index + 1, ordinal: ordinal, occurrence: occurrence))
      }
    }
    return found
  }

  private func rebuildRows() {
    guard scan == nil else { return }
    let fresh = ImageUsage.rows(episodes: episodes, uses: uses, files: files, names: names)
    if fresh != rows { rows = fresh }
  }
}
