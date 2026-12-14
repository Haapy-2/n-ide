import Foundation
import NovelCore
import Observation

/// Saves the design window's open canvas (PLAN ch.20 #5, decision 60).
/// - C1: nothing is saved while a drag is in progress; a save follows 1 s after the last change, and at most 10 s after the
///   first unsaved one so steady typing still lands. The main thread only copies the value; encoding and the atomic write
///   happen inside `SaveQueue`.
/// - C2: one `SaveQueue` line per canvas with rising change numbers, so a late old save never covers a newer one.
/// - C5: a save writes only if the file is still what the app last saw. An outside change with no app edits is loaded;
///   with app edits the app's canvas goes into a `conflict` snapshot first and the user chooses.
/// - Decision 60: leaving a canvas (another document, window close, quit) snapshots it if it changed since the last snapshot.
@MainActor
@Observable
final class CanvasAutosaver {
  enum Status: Equatable {
    case idle
    case pending
    case saving
    case failed(String)
  }

  struct Conflict: Equatable {
    let plot: DocumentID
    let disk: CanvasFile
    let diskData: Data
  }

  private(set) var plot: DocumentID?
  private(set) var canvas = CanvasFile()
  private(set) var status: Status = .idle
  /// Why the open canvas is read-only (newer format, unreadable, broken with no backup): it is never saved over.
  private(set) var readOnlyReason: String?
  /// How the canvas was opened, so the pane can say it was repaired or taken from the backup.
  private(set) var opened: CanvasOpen?
  private(set) var conflict: Conflict?
  /// Bumped when the disk version replaced the canvas: the pane drops its ⌘Z history then.
  private(set) var reloadCount = 0
  /// Opening or closing is under way: edits are refused, since the canvas is about to be replaced or put away.
  private var switching = 0
  var isSwitching: Bool { switching > 0 }

  /// Posted before the open canvas is left, replaced or put away, so a card still being written is written into it first
  /// (edits are refused once switching starts).
  static let willLeave = Notification.Name("CanvasAutosaver.willLeave")

  @ObservationIgnored private let store: ProjectStore
  @ObservationIgnored private let queue: SaveQueue
  @ObservationIgnored private let quietDelay: Duration
  @ObservationIgnored private let longestDelay: Duration
  /// One counter for every canvas, so numbers keep rising per `SaveQueue` target even after switching back and forth.
  @ObservationIgnored private var lastChange = 0
  @ObservationIgnored private var change = 0
  @ObservationIgnored private var savedChange = 0
  @ObservationIgnored private var snapshotChange = 0
  /// File bytes as the app last read or wrote them (nil = no file).
  @ObservationIgnored private var baseline: Data? {
    didSet { baselineGeneration += 1 }
  }
  /// Lets `checkDisk` see that its read went stale while it waited (a save of ours landed meanwhile).
  @ObservationIgnored private var baselineGeneration = 0
  @ObservationIgnored private var dragging = false
  @ObservationIgnored private var firstUnsaved: ContinuousClock.Instant?
  @ObservationIgnored private var pendingSave: Task<Void, Never>?
  @ObservationIgnored private var saving: Task<Void, Never>?
  @ObservationIgnored private var snapshotting: Task<Void, Never>?
  /// How many `leave` snapshots to keep per canvas (the Settings keep count).
  @ObservationIgnored var retention: () -> Int = {
    let stored = UserDefaults.standard.object(forKey: AppSettingKey.snapshotRetention) as? Int ?? 50
    return EpisodeSnapshotter.Settings(retention: stored).retention
  }

  /// Reads the file for `checkDisk`. Replaceable so a test can stand in for a slow (iCloud) read.
  @ObservationIgnored var readDisk: @Sendable (ProjectStore, DocumentID) throws -> CanvasOnDisk = { try $0.canvasOnDisk($1) }

  init(store: ProjectStore, queue: SaveQueue, quietDelay: Duration = .seconds(1), longestDelay: Duration = .seconds(10)) {
    self.store = store
    self.queue = queue
    self.quietDelay = quietDelay
    self.longestDelay = longestDelay
    CanvasAutosaverRegistry.shared.register(self)
  }

  var hasUnsavedChanges: Bool { plot != nil && change > savedChange }

  var hasWorkBeforeQuit: Bool {
    hasUnsavedChanges || saving != nil || snapshotting != nil || (plot != nil && change != snapshotChange)
  }

  // MARK: - Opening and leaving

  /// Leave the current canvas (save, snapshot) and open `id`. Reading runs off the main thread.
  func open(_ id: DocumentID) async {
    NotificationCenter.default.post(name: Self.willLeave, object: self)
    switching += 1
    defer { switching -= 1 }
    await close()
    plot = id
    change = lastChange
    savedChange = change
    snapshotChange = change
    let store = store
    do {
      let read = try await Task.detached { () -> (CanvasFile, CanvasOpen, Data?) in
        let read = try store.readCanvas(id)
        guard case .canvas(_, let data) = try store.canvasOnDisk(id) else { return (read.canvas, read.how, nil) }
        return (read.canvas, read.how, data)
      }.value
      guard plot == id else { return }
      canvas = read.0
      opened = read.1
      baseline = read.2
    } catch {
      guard plot == id else { return }
      readOnlyReason = (error as? ProjectError)?.userMessage ?? error.localizedDescription
    }
  }

  /// Save and snapshot the open canvas, then show none.
  func close() async {
    NotificationCenter.default.post(name: Self.willLeave, object: self)
    switching += 1
    defer { switching -= 1 }
    await leave()
    plot = nil
    canvas = CanvasFile()
    status = .idle
    readOnlyReason = nil
    opened = nil
    conflict = nil
    baseline = nil
  }

  /// Finish saving and take the leave snapshot if the canvas changed since the last one. Stays open.
  func leave() async {
    NotificationCenter.default.post(name: Self.willLeave, object: self)
    await flush()
    guard let plot, readOnlyReason == nil, change != snapshotChange else { return }
    snapshotChange = change
    let value = canvas
    let store = store
    let keep = retention()
    let previous = snapshotting
    let task = Task {
      await previous?.value
      await Task.detached {
        guard let data = try? value.diskData() else { return }
        _ = try? store.writeCanvasSnapshot(data, plot: plot, kind: .leave, skipIfSameAsLatest: true)
        _ = try? store.pruneCanvasSnapshots(of: plot, keeping: keep)
      }.value
    }
    snapshotting = task
    await task.value
    if snapshotting == task { snapshotting = nil }
  }

  // MARK: - Editing

  /// Apply one edit. Ignored with no canvas, a read-only one, or while opening or closing. Returns whether anything changed.
  @discardableResult
  func edit(_ change: (inout CanvasFile) -> Void) -> Bool {
    guard plot != nil, readOnlyReason == nil, switching == 0 else { return false }
    var next = canvas
    change(&next)
    guard next != canvas else { return false }
    canvas = next
    lastChange += 1
    self.change = lastChange
    if firstUnsaved == nil { firstUnsaved = .now }
    if status != .saving { status = .pending }
    scheduleSave()
    return true
  }

  func beginDrag() {
    dragging = true
    pendingSave?.cancel()
    pendingSave = nil
  }

  func endDrag() {
    dragging = false
    // A long drag must not count against the 10 s limit: the 1 s wait starts when it ends.
    if hasUnsavedChanges { firstUnsaved = .now }
    scheduleSave()
  }

  // MARK: - Saving

  private func scheduleSave() {
    pendingSave?.cancel()
    pendingSave = nil
    guard !dragging, hasUnsavedChanges, let firstUnsaved else { return }
    let wait = max(.zero, min(quietDelay, longestDelay - (ContinuousClock.now - firstUnsaved)))
    pendingSave = Task { [weak self] in
      try? await Task.sleep(for: wait)
      guard !Task.isCancelled else { return }
      self?.save()
    }
  }

  /// Save now (a drag in progress ends first) and wait for every save so far.
  func flush() async {
    dragging = false
    pendingSave?.cancel()
    pendingSave = nil
    save()
    await saving?.value
  }

  private func save() {
    guard let plot, hasUnsavedChanges, !dragging, conflict == nil, readOnlyReason == nil else { return }
    let value = canvas
    let change = change
    firstUnsaved = nil
    status = .saving
    let previous = saving
    let store = store
    let queue = queue
    let task = Task { [weak self] in
      // The previous save may move the baseline, so read it only after that one is done.
      await previous?.value
      guard let self else { return }
      let baseline = self.baseline
      do {
        let result = try await queue.save(
          .canvas(plot), change: change,
          writeReturning: { try store.writeCanvas(value, id: plot, ifDiskIs: baseline) },
          didWrite: { $0 != .changedOnDisk })
        switch result {
        case .written(let data)?:
          self.baseline = data
          savedChange = max(savedChange, change)
        case .changedOnDisk?:
          await startConflict(plot, appCanvas: value)
        case nil:
          break
        }
        if self.plot == plot { status = hasUnsavedChanges ? .pending : .idle }
      } catch {
        status = .failed((error as? ProjectError)?.userMessage ?? error.localizedDescription)
      }
    }
    saving = task
    Task { [weak self] in
      await task.value
      if self?.saving == task { self?.saving = nil }
    }
  }

  // MARK: - Outside changes (C5)

  /// Look for a change made outside the app (on activation). Loads it when the app has no unsaved edits.
  func checkDisk() async {
    guard let plot, readOnlyReason == nil, conflict == nil, !dragging else { return }
    await saving?.value
    let generation = baselineGeneration
    let store = store
    let readDisk = readDisk
    guard let disk = try? await Task.detached(operation: { try readDisk(store, plot) }).value,
      case .canvas(let diskCanvas, let data) = disk, self.plot == plot, conflict == nil,
      baselineGeneration == generation, saving == nil, data != baseline
    else { return }
    if hasUnsavedChanges {
      await startConflict(plot, appCanvas: canvas)
    } else {
      load(diskCanvas, data: data)
    }
  }

  private func startConflict(_ plot: DocumentID, appCanvas: CanvasFile) async {
    let store = store
    let disk = try? await Task.detached { () -> (CanvasFile, Data)? in
      if let data = try? appCanvas.diskData() { _ = try store.writeCanvasSnapshot(data, plot: plot, kind: .conflict) }
      guard case .canvas(let canvas, let data) = try store.canvasOnDisk(plot) else { return nil }
      return (canvas, data)
    }.value
    guard self.plot == plot else { return }
    guard let disk else {
      // The outside file is gone or broken again: nothing to choose, the next save writes the app's canvas.
      baseline = nil
      if hasUnsavedChanges {
        if firstUnsaved == nil { firstUnsaved = .now }
        scheduleSave()
      }
      return
    }
    conflict = Conflict(plot: plot, disk: disk.0, diskData: disk.1)
    pendingSave?.cancel()
    pendingSave = nil
  }

  /// Keep the app's canvas: the outside version is kept as an `external` snapshot, then the app's is saved over it.
  func keepAppVersion() async {
    guard let conflict, conflict.plot == plot else { return }
    let store = store
    _ = try? await Task.detached {
      try store.writeCanvasSnapshot(conflict.diskData, plot: conflict.plot, kind: .external)
    }.value
    baseline = conflict.diskData
    self.conflict = nil
    await flush()
  }

  /// Use the outside canvas. The app's is already in the `conflict` snapshot.
  func useDiskVersion() {
    guard let conflict, conflict.plot == plot else { return }
    self.conflict = nil
    load(conflict.disk, data: conflict.diskData)
  }

  private func load(_ disk: CanvasFile, data: Data) {
    pendingSave?.cancel()
    pendingSave = nil
    canvas = disk
    baseline = data
    lastChange += 1
    change = lastChange
    savedChange = change
    // Not an edit made here, so no leave snapshot for it.
    snapshotChange = change
    firstUnsaved = nil
    status = .idle
    reloadCount += 1
  }
}

/// Canvas savers alive now, so quit can wait for them like the episode savers.
@MainActor
final class CanvasAutosaverRegistry {
  static let shared = CanvasAutosaverRegistry()
  private var items: [WeakSaver] = []

  private struct WeakSaver {
    weak var value: CanvasAutosaver?
  }

  func register(_ saver: CanvasAutosaver) {
    items.removeAll { $0.value == nil }
    items.append(WeakSaver(value: saver))
  }

  var all: [CanvasAutosaver] { items.compactMap(\.value) }
}
