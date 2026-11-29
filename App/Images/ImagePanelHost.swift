import NovelCore
import SwiftUI

/// The picture panel with its right-click actions (PLAN ch.19 #8, decisions 52·55): rename, where it is used, Finder,
/// swap for another picture in every episode, and the Trash for unused pictures. Prompts live here so the workspace stays small.
struct ImagePanelHost: View {
  let model: ProjectModel
  let inset: CGFloat
  let toasts: ToastCenter
  let undoManager: UndoManager?
  let onReveal: (EpisodeID, ImageUsage.Occurrence) -> Void
  /// ⌘Z (false) / ⇧⌘Z (true) while the panel has focus, through the workspace's confirmation like the episode list.
  let onUndoCommand: (_ isRedo: Bool) -> Void

  @State private var renaming: ImageUsage.Row?
  @State private var nameText = ""
  @State private var trashing: ImageUsage.Row?
  @State private var isSwapping = false
  @State private var editing: ImageUsage.Row?

  var body: some View {
    ImagePanel(
      index: model.imageUsage, project: model.store.layout, inset: inset,
      texts: { model.autosaver.searchTexts() },
      episodes: model.episodes.map(\.id), names: model.project.images,
      onReveal: onReveal,
      onAddFiles: { addFiles($0) },
      menu: { row in menu(for: row) },
      onUndoCommand: onUndoCommand)
      .alert("그림 이름", isPresented: isRenaming) {
        TextField("이름", text: $nameText)
        Button("변경") { commitRename() }
        Button("취소", role: .cancel) { renaming = nil }
      } message: {
        Text("작품 안에서 보이는 이름만 바뀌어요. 원고와 그림 파일은 그대로예요.")
      }
      .sheet(item: $editing) { row in
        ImageEditSheet(
          url: model.store.layout.imageFile(named: row.fileName), title: "'\(row.name)' 자르기·돌리기",
          onCancel: { editing = nil },
          onApply: { edit in
            editing = nil
            applyEdit(edit, to: row)
          })
      }
      .alert(trashTitle, isPresented: isTrashing) {
        Button("휴지통으로 이동", role: .destructive) { commitTrash() }
        Button("취소", role: .cancel) { trashing = nil }
      } message: {
        Text("원고와 스냅샷 어디에도 쓰이지 않았는지 한 번 더 확인하고 옮겨요. ⌘Z나 휴지통에서 되살릴 수 있어요.")
      }
  }

  // MARK: - Menu

  @ViewBuilder
  private func menu(for row: ImageUsage.Row) -> some View {
    Button("이름 바꾸기…") {
      nameText = row.name
      renaming = row
    }
    let uses = model.imageUsage.uses(of: row.fileName)
    if uses.isEmpty {
      Button("쓰인 곳 없음") {}.disabled(true)
    } else {
      Menu("쓰인 곳") {
        ForEach(uses) { use in
          Button(Self.label(use, in: uses)) { onReveal(use.episodeID, use.occurrence) }
        }
      }
    }
    if !row.isMissing {
      Button("Finder에서 보기") { showInFinder(row) }
    }
    Divider()
    Button("자르기·돌리기…") { editing = row }
      .disabled(row.isMissing || isSwapping)
    // An unused picture has no lines to point elsewhere.
    Button("다른 그림으로 바꾸기…") { swap(row) }
      .disabled(row.firstUse == nil || isSwapping)
    if row.firstUse == nil, !row.isMissing {
      Button("휴지통으로 이동…") { trashing = row }
    }
  }

  static func keptNotice(_ place: ImageCleanup.Place) -> String {
    switch place {
    case .manuscript: "그 사이 원고에 쓰여서 옮기지 않았어요"
    case .trashedEpisode: "휴지통에 보낸 회차에 쓰여 있어서 남겨 뒀어요"
    case .snapshot: "스냅샷에 쓰여 있어서 남겨 뒀어요"
    }
  }

  /// `2화`, or `5화 (2번째)` when that episode uses the picture more than once.
  static func label(_ use: ImageUsageIndex.Use, in uses: [ImageUsageIndex.Use]) -> String {
    let inEpisode = uses.filter { $0.episodeID == use.episodeID }.count
    return inEpisode > 1 ? "\(use.number)화 (\(use.ordinal)번째)" : "\(use.number)화"
  }

  // MARK: - Actions

  private var isRenaming: Binding<Bool> {
    Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
  }

  private var isTrashing: Binding<Bool> {
    Binding(get: { trashing != nil }, set: { if !$0 { trashing = nil } })
  }

  private var trashTitle: String {
    "'\(trashing?.name ?? "")' 그림을 휴지통으로 옮길까요?"
  }

  private func commitRename() {
    guard let row = renaming else { return }
    renaming = nil
    model.renameImage(ImageID(fileName: row.fileName), to: nameText, undoManager: undoManager)
  }

  private func commitTrash() {
    guard let row = trashing else { return }
    trashing = nil
    // The menu was built from the panel's last look; a line may have appeared since (another window, an undo).
    guard model.imageUsage.uses(of: row.fileName).isEmpty else {
      toasts.show("그 사이 원고에 쓰여서 옮기지 않았어요", systemImage: "exclamationmark.circle")
      return
    }
    Task {
      do {
        try await model.trashImage(fileName: row.fileName, undoManager: undoManager)
        toasts.show("휴지통으로 옮겼어요", systemImage: "trash")
      } catch let error as ImageInUse {
        toasts.show(Self.keptNotice(error.place), systemImage: "exclamationmark.circle")
      } catch is ImageScanIncomplete {
        toasts.show("읽지 못한 원고나 스냅샷이 있어서 옮기지 않았어요", systemImage: "exclamationmark.circle")
      } catch {
        toasts.show("휴지통으로 옮기지 못했어요. 파일은 그대로예요.", systemImage: "exclamationmark.circle")
      }
    }
  }

  private func showInFinder(_ row: ImageUsage.Row) {
    SystemDialogs.revealInFinder(model.store.layout.imageFile(named: row.fileName))
    toasts.show("Finder에서 파일 이름을 바꾸면 원고의 그림이 끊겨요. 이름은 여기서 바꿔 주세요.", systemImage: "info.circle")
  }

  /// Finder pictures dropped on the panel: copied into `images/` with their names, no line.
  /// The copy is written fully before the name is saved, so a quit in between leaves a "recovered" picture, never a broken one.
  private func addFiles(_ urls: [URL]) {
    let store = model.store
    Task {
      let results = await Task.detached(priority: .userInitiated) {
        urls.map { url in Result { () throws(ImageImporter.Failure) in try ImageImporter.write(.file(url), to: store) } }
      }.value
      let metas = results.compactMap { try? $0.get().meta }
      if !metas.isEmpty { model.addImageNames(metas) }
      model.imageUsage.refreshFiles()
      if let notice = ImageImporter.failureNotice(results) { toasts.show(notice, systemImage: "exclamationmark.circle") }
    }
  }

  // MARK: - Swap (decision 55)

  private func swap(_ row: ImageUsage.Row) {
    guard !isSwapping, let url = SystemDialogs.askImages(multiple: false).first else { return }
    isSwapping = true
    let store = model.store
    Task {
      defer { isSwapping = false }
      let result = await Task.detached(priority: .userInitiated) {
        Result { () throws(ImageImporter.Failure) in try ImageImporter.write(.file(url), to: store) }
      }.value
      guard case .success(let imported) = result else {
        if let notice = ImageImporter.failureNotice([result]) { toasts.show(notice, systemImage: "exclamationmark.circle") }
        return
      }
      guard imported.fileName != row.fileName else { return }
      // The new picture takes over the name the writer knows; the old file keeps its own and shows as unused.
      if imported.meta != nil {
        model.addImageNames([ImageMeta(id: ImageID(fileName: imported.fileName), name: row.name)])
      }
      model.imageUsage.refreshFiles()
      let candidates = Array(Set(model.imageUsage.uses(of: row.fileName).map(\.episodeID)))
      let report = await ImageSwap.run(
        from: row.fileName, to: imported.fileName, in: candidates, memo: "그림 '\(row.name)' 바꾸기", model: model)
      finishSwap(report, name: row.name, old: row.fileName, new: imported.fileName, undoing: false, registers: true)
    }
  }

  /// From the panel, the cropped or turned copy replaces the picture in every episode that uses it (decision 56),
  /// on the same path and undo as `다른 그림으로 바꾸기`. An unused picture just gets its copy.
  private func applyEdit(_ edit: ImageEdit, to row: ImageUsage.Row) {
    guard !isSwapping else { return }
    isSwapping = true
    Task {
      defer { isSwapping = false }
      let copy: String
      switch await model.makeEditedCopy(of: row.fileName, edit: edit) {
      case .success(let made): copy = made
      case .failure(let failure):
        toasts.show(failure.notice, systemImage: "exclamationmark.circle")
        return
      }
      let candidates = Array(Set(model.imageUsage.uses(of: row.fileName).map(\.episodeID)))
      guard !candidates.isEmpty else {
        toasts.show(
          "새 그림 \(KoreanParticle.attach(.objectMarker, to: "'\(ImageEdit.editedName(row.name))'")) 만들었어요",
          systemImage: "photo")
        return
      }
      let report = await ImageSwap.run(
        from: row.fileName, to: copy, in: candidates, memo: "그림 '\(row.name)' 자르기·돌리기", model: model)
      finishSwap(report, name: row.name, old: row.fileName, new: copy, undoing: false, registers: true)
    }
  }

  /// Toast with 되돌리기, and the window's ⌘Z, both run the same swap backwards on the episodes that changed.
  private func finishSwap(
    _ report: ImageSwap.Report, name: String, old: String, new: String, undoing: Bool, registers: Bool
  ) {
    var parts = [
      report.count > 0
        ? (undoing ? "\(report.episodes.count)개 회차의 그림을 되돌렸어요" : "\(report.episodes.count)개 회차의 그림을 바꿨어요")
        : "바꾼 곳이 없어요"
    ]
    if report.skipped > 0 { parts.append("\(report.skipped)개 회차는 건너뛰었어요") }
    // Episodes other than the open one were rewritten on disk, which the live index doesn't see.
    model.imageUsage.rescan(texts: model.autosaver.searchTexts())
    guard report.count > 0 else {
      toasts.show(parts.joined(separator: " · "), systemImage: "exclamationmark.circle")
      return
    }
    if registers { registerSwap(name: name, from: new, to: old, lines: report.changed, undoing: true) }
    toasts.show(
      parts.joined(separator: " · "), systemImage: "photo",
      action: !registers ? nil : .init(title: "되돌리기") {
        // Only if the swap is still the latest window action; otherwise ⌘Z would undo something else.
        if undoManager?.undoActionName == Self.actionName { undoManager?.undo() }
      },
      duration: .seconds(5))
  }

  static let actionName = "그림 바꾸기"

  /// When ⌘Z/⇧⌘Z reaches it: register the opposite swap right away (inside the undo, so it lands on the right stack),
  /// then run this one. Both directions touch only the lines the first swap changed.
  private func registerSwap(name: String, from old: String, to new: String, lines: ImageSwap.Lines, undoing: Bool) {
    undoManager?.registerUndo(withTarget: model) { _ in
      MainActor.assumeIsolated {
        registerSwap(name: name, from: new, to: old, lines: lines, undoing: !undoing)
        runSwap(name: name, from: old, to: new, lines: lines, undoing: undoing)
      }
    }
    undoManager?.setActionName(Self.actionName)
  }

  private func runSwap(name: String, from old: String, to new: String, lines: ImageSwap.Lines, undoing: Bool) {
    isSwapping = true
    Task {
      defer { isSwapping = false }
      let memo = undoing ? "그림 '\(name)' 바꾸기 되돌림" : "그림 '\(name)' 다시 바꾸기"
      let report = await ImageSwap.run(from: old, to: new, in: [], only: lines, memo: memo, model: model)
      finishSwap(report, name: name, old: old, new: new, undoing: undoing, registers: false)
    }
  }
}
