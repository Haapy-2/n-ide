import NovelCore
import SwiftUI

/// Workspace for one project: glass sidebar + opaque paper editor area.
/// The writing window shows episodes and pictures; the design window shows materials and plots (PLAN ch.20 #0, decision 59).
/// Both share this view so documents keep the editor, snapshots, conflict prompts and sidebar undo that episodes have.
struct WorkspaceView: View {
  static let sidebarMinWidth: CGFloat = 200

  enum Role { case writing, design }

  /// nil is for previews/snapshots: bodies aren't read and the list can't change.
  private let model: ProjectModel?
  private let previewProject: ProjectFile?
  private let role: Role
  @AppStorage(AppSettingKey.sidebarSeesThroughWindow) private var sidebarSeesThroughWindow = true
  @AppStorage(AppSettingKey.sidebarStyle) private var sidebarStyle: SidebarStyle = .card
  @AppStorage(AppSettingKey.characterCountGoalBasis) private var goalBasis: CharacterCountBasis = .withSpaces
  @AppStorage(AppSettingKey.collapsedEpisodeGroups) private var collapsedText = ""
  @State private var selection: EpisodeID?
  @Environment(\.openWindow) private var openWindow
  @AppStorage(AppSettingKey.canvasFollowsWriting) private var followsWriting = true
  /// Materials document or plot memo shown in the editor instead of an episode (decision 58). Opening one clears `selection`,
  /// and picking an episode closes it.
  @State private var openDocument: DocumentID?
  /// Which side of each plot the design window shows; a plot opens on its canvas.
  @State private var plotPages: [DocumentID: PlotPage] = [:]
  /// Opening and closing canvases run one after another, so a quick canvas → memo → canvas can't interleave.
  @State private var canvasChain: Task<Void, Never>?
  /// Multiple selected episodes (⌘-click, ⇧-click). Used for grouping.
  @State private var marked: Set<EpisodeID> = []
  /// Shared by the View menu (⌥⌘S) and the sidebar button (system one, or SidebarToggleItem in card style).
  @State private var columnVisibility: NavigationSplitViewVisibility = .all
  /// Episodes to group (name prompt is up)
  @State private var grouping: Set<EpisodeID>?
  @State private var groupTitle = ""
  @State private var naming: EpisodeNaming?
  @State private var batchRenaming: BatchRenameSheet.Request?
  @State private var trashing: EpisodeID?
  @State private var settingGoal: EpisodeID?
  @State private var goalText = ""
  @State private var alertMessage: String?
  /// Snapshot to attach a memo to. Filled when the toast's "메모 달기" is pressed; when non-nil the memo field appears.
  @State private var memoTarget: Snapshot?
  /// Toast at the top right of the editor (⌘S save, take snapshot).
  @State private var toasts = ToastCenter()
  @State private var memoText = ""
  /// Open snapshot panel (⇧⌘S). nil = closed.
  @State private var snapshotBrowser: SnapshotBrowser?
  /// Whether the editor had focus when the panel opened. Focus is returned there on close.
  @State private var editorHadFocus = false
  /// Give the editor focus when the search panel closes: it had focus when the panel opened (same as the snapshot panel),
  /// or ↩ in the search field showed a match there.
  @State private var searchReturnsFocus = false
  /// Sidebar undo awaiting confirmation. When non-nil the confirmation appears.
  @State private var pendingUndo: PendingUndo?
  @State private var stopAskingUndo = false
  /// Project search. Created on first open; phrase and results remain after closing (resumes on reopen).
  @State private var search: ProjectSearch?
  /// Project-wide replace. Created together with search.
  @State private var replace: ProjectReplace?
  /// Open replace-all revert sheet. nil = closed.
  @State private var revertSession: RevertSession?
  /// Episode chosen in the replaced-episodes list. The snapshot panel opens after its body is loaded into the editor.
  @State private var snapshotRequest: SnapshotRequest?
  @State private var showingSearch = false
  /// Document picked by a sidebar click: the editor takes focus once it shows it, so typing can start right away.
  @State private var focusEditorWhenShown: EpisodeID?
  /// Measured left padding for both sidebar panels. Kept here so it survives panel switches (EpisodeList.measuredInset).
  @State private var listInset: CGFloat?
  @State private var searchInset: CGFloat?
  /// Incremented on every ⇧⌘F to focus the input field.
  @State private var searchFocusRequest = 0
  /// Go to a search result. Handled after the editor loads that episode's body.
  @State private var reveal: TextReveal?
  /// `자르기·돌리기…` from a picture in the body (decision 56)
  @State private var bodyImageEdit: BodyImageEdit?
  @State private var cleaningImages = false
  @State private var exportingRange: ClosedRange<Int>?
  /// The window's undo history. The editor keeps per-episode histories, so ⌘Z uses this when the sidebar has focus.
  @Environment(\.undoManager) private var undoManager
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// When this window comes to the front (key window), Settings shows this project's goal.
  @Environment(\.appearsActive) private var appearsActive

  init(model: ProjectModel, role: Role = .writing) {
    self.model = model
    self.role = role
    previewProject = nil
    let hidden = ProjectWindowPlacement.shared.memory(for: model.store.layout.root).sidebarHidden(for: role)
    _columnVisibility = State(initialValue: hidden ? .detailOnly : .all)
    guard role == .writing else { return }
    let ids = model.episodes.map(\.id)
    _selection = State(initialValue: EpisodeViewStates.shared.lastOpened(among: ids) ?? ids.first)
  }

  init(previewProject: ProjectFile) {
    model = nil
    role = .writing
    self.previewProject = previewProject
    _selection = State(initialValue: previewProject.episodes.first?.id)
  }

  /// The card is inset 8pt from the column's leading edge; 248 makes the card itself 240 as in the mockup.
  private var sidebarIdealWidth: CGFloat { sidebarStyle == .card ? 248 : 240 }

  private var project: ProjectFile { model?.project ?? previewProject! }

  /// Saver of this window's editor: one per editor, so the design window has its own (`ProjectModel.documentAutosaver`).
  private var saver: EpisodeAutosaver? { model.map { role == .design ? $0.documentAutosaver : $0.autosaver } }

  /// What the editor shows: the open document's body, or the selected episode. Snapshots follow this.
  private var openBody: EpisodeID? { canvasPlot == nil ? openDocument?.bodyID ?? selection : nil }

  /// The plot whose canvas the design window shows, if any.
  private var canvasPlot: DocumentID? {
    guard role == .design, let openDocument, isPlot(openDocument), plotPages[openDocument] != .memo else { return nil }
    return openDocument
  }

  private func isPlot(_ id: DocumentID) -> Bool { model?.shelf(of: id) == .plots }

  /// The editor is about to give way to a canvas: copy its body and start saving now, while it still exists.
  private func show(document id: DocumentID?, page: PlotPage? = nil) {
    if let id, let page { plotPages[id] = page }
    let showsCanvas = id.map { isPlot($0) && plotPages[$0] != .memo } ?? false
    if showsCanvas, openBody != nil { saver?.leaveEpisode() }
    openDocument = id
  }

  private func plotPage(_ id: DocumentID) -> Binding<PlotPage> {
    Binding(get: { plotPages[id] ?? .canvas }, set: { show(document: id, page: $0) })
  }

  var body: some View {
    NavigationSplitView(columnVisibility: $columnVisibility) {
      sidebar
        .modifier(SidebarCardBackground(style: sidebarStyle))
        .toolbar(removing: sidebarStyle == .card ? .sidebarToggle : nil)
        .toolbar {
          if sidebarStyle == .card {
            // Without it the item sits next to the traffic lights; the mockup has it at the card's right edge.
            ToolbarSpacer(.flexible)
            SidebarToggleItem(isSidebarVisible: columnVisibility != .detailOnly, toggle: toggleSidebar)
          }
        }
        // Must stay the last modifier of the column: `.background` or `.toolbar` outside it silently drops the limits.
        .navigationSplitViewColumnWidth(min: Self.sidebarMinWidth, ideal: sidebarIdealWidth, max: 340)
    } detail: {
      detail
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.paper)
        .overlay { ToastOverlay(center: toasts) }
        // Title and buttons attach to the editor-side toolbar. On the sidebar side only the sidebar width shows, cutting long titles.
        .navigationTitle(role == .design ? designTitle : project.title)
        .navigationSubtitle(role == .design ? "설계 · \(project.title)" : selectedEpisodeLabel)
        .toolbar {
          if role == .design {
            ToolbarItem {
              HStack(spacing: 6) {
                Toggle("따라가기", isOn: $followsWriting)
                  .toggleStyle(.switch)
                  .controlSize(.mini)
                  .labelsHidden()
                Text("따라가기").font(.system(size: 12)).foregroundStyle(.mutedInk)
              }
              .help("집필 창에서 회차를 바꾸면 이어진 카드로 옮겨 가요")
            }
          }
          if role == .design, let openDocument, isPlot(openDocument) {
            ToolbarItem {
              Picker("플롯 보기", selection: plotPage(openDocument)) {
                Text("캔버스").tag(PlotPage.canvas)
                Text("메모").tag(PlotPage.memo)
              }
              .pickerStyle(.segmented)
            }
          }
          if role == .writing {
            ToolbarItem {
              Button("새 회차", systemImage: "square.and.pencil") { addEpisode(after: selection) }
                .disabled(model == nil)
            }
            ToolbarItem {
              Button("작품 전체 검색", systemImage: "magnifyingglass") { openSearch() }
                .disabled(model == nil)
            }
          }
        }
    }
    .overlay {
      if let snapshotBrowser {
        SnapshotPanel(
          browser: snapshotBrowser, title: snapshotPanelTitle,
          hasConflict: saver?.conflicts[snapshotBrowser.episodeID] != nil,
          imageNames: project.images, onClose: closeSnapshots, onRestore: restoreSnapshot)
      }
    }
    .frame(minWidth: 720, minHeight: 480)
    .background {
      if let model {
        WindowPlacementProbe(folder: model.store.layout.root, role: role, sidebarHidden: sidebarHidden)
      }
    }
    .onChange(of: columnVisibility) {
      if let model {
        ProjectWindowPlacement.shared.sidebarChanged(
          columnVisibility == .detailOnly, folder: model.store.layout.root, role: role)
      }
    }
    // Making the window background a translucent material lets other apps and the desktop show through the floating glass sidebar.
    // The paper (editor area) is opaque paper color, so nothing shows through on the body side.
    .modifier(SeeThroughWindowBackground(isEnabled: sidebarSeesThroughWindow))
    // Lets the episode menu (EpisodeCommands) send commands to the front window's workspace.
    .focusedSceneValue(\.workspaceActions, model == nil ? nil : actions)
    .alert(groupingTitle, isPresented: isGrouping) {
      TextField("묶음 이름", text: $groupTitle)
      Button("묶기") { commitGrouping() }
      Button("취소", role: .cancel) { grouping = nil }
    } message: {
      Text("떨어져 있는 회차는 맨 앞 회차 자리로 모여요. ⌘Z로 되돌릴 수 있어요.")
    }
    .alert("목표 글자 수", isPresented: isSettingGoal) {
      TextField("글자 수", text: $goalText)
      Button("이 회차만") { commitGoal(alsoForNewEpisodes: false) }
      Button("새 회차에도 쓰기") { commitGoal(alsoForNewEpisodes: true) }
      Button("취소", role: .cancel) { settingGoal = nil }
    } message: {
      Text("\(goalBasis.title) 기준으로 셉니다. 지금 새 회차는 \(project.settings.defaultEpisodeGoal.formatted())자로 시작해요.")
    }
    .modifier(undoConfirmationDialog)
    .alert("스냅샷 메모", isPresented: isWritingMemo) {
      TextField("메모 (선택)", text: $memoText)
      Button("확인") { commitMemo() }
      Button("메모 없이", role: .cancel) { memoTarget = nil }
    } message: {
      Text("나중에 알아보기 쉽게 한 줄 남길 수 있어요.")
    }
    .alert(trashTitle, isPresented: isTrashing) {
      Button("휴지통으로 이동", role: .destructive) { commitTrash() }
      Button("취소", role: .cancel) { trashing = nil }
    } message: {
      Text("본문 파일을 휴지통으로 옮겨요. 휴지통에서 꺼내면 되살릴 수 있어요.")
    }
    .alert(conflictTitle, isPresented: isShowingConflict, presenting: readyConflict) { conflict in
      Button("이 앱의 내용 쓰기") { Task { await saver?.keepAppVersion(conflict.episodeID) } }
      Button("바깥에서 바뀐 내용 쓰기") { Task { await saver?.useDiskVersion(conflict.episodeID) } }
    } message: { conflict in
      Text(conflictMessage(conflict))
    }
    .alert("알림", isPresented: isShowingAlert) {
      Button("확인") { alertMessage = nil; model?.errorMessage = nil }
    } message: {
      Text(alertMessage ?? model?.errorMessage ?? "")
    }
    .sheet(item: $batchRenaming) { request in
      BatchRenameSheet(
        episodes: project.episodes, targetIDs: request.episodeIDs, onCancel: { batchRenaming = nil },
        onRename: { rule in
          batchRenaming = nil
          renameBatch(request.episodeIDs, by: rule)
        })
    }
    .sheet(item: $bodyImageEdit) { request in
      if let model {
        ImageEditSheet(
          url: model.store.layout.imageFile(named: request.fileName),
          title: "'\(model.imageName(fileName: request.fileName))' 자르기·돌리기", onCancel: { bodyImageEdit = nil },
          onApply: { edit in
            bodyImageEdit = nil
            Task {
              switch await model.makeEditedCopy(of: request.fileName, edit: edit) {
              case .success(let copy): request.place(copy)
              case .failure(let failure): toasts.show(failure.notice, systemImage: Toast.failureImage)
              }
            }
          })
      }
    }
    .sheet(isPresented: isExporting) {
      SerialExportSheet(
        episodes: project.episodes, initial: exportingRange ?? 1...1, onCancel: { exportingRange = nil },
        onExport: { range, format in
          exportingRange = nil
          if let model { exportSerial(range, format: format, model: model) }
        })
    }
    .sheet(isPresented: $cleaningImages) {
      if let model {
        ImageCleanupSheet(
          model: model, onCancel: { cleaningImages = false },
          onTrash: { files in
            cleaningImages = false
            trashUnusedImages(files, model: model)
          })
      }
    }
    .sheet(item: $revertSession) { session in
      RevertSheet(
        session: session, episodes: project.episodes, onCancel: { revertSession = nil },
        onRevert: { ids in
          revertSession = nil
          performRevert(session.undoable.record, ids)
        })
    }
    // If editor ⌘Z undid only the open episode's replace all, say the other episodes can be reverted too.
    .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidUndoChange)) { note in
      guard let manager = note.object as? UndoManager, let model, model.autosaver.ownsEditorUndo(manager),
        manager.redoActionName == ProjectReplace.actionName, let replace, let last = replace.history.last
      else { return }
      toasts.show(
        "이 회차만 되돌렸어요", systemImage: "arrow.uturn.backward",
        action: last.entries.count > 1 ? .init(title: "모든 회차 되돌리기") { beginRevert() } : nil,
        duration: .seconds(5))
    }
    .modifier(DesignWindowLink(model: role == .writing ? model : nil, episodes: project.episodes, selection: $selection, reveal: $reveal))
    .onChange(of: selection) {
      if selection != nil { openDocument = nil }
      // Moving episodes via menu/shortcut/search shrinks a multi-selection to that one episode.
      if let selection, !marked.contains(selection) { marked = [selection] }
    }
    // Close the panel when leaving the body it was showing (moving via menu/shortcut or trashing it).
    .onChange(of: openBody) {
      if snapshotBrowser?.episodeID != openBody { closeSnapshots() }
      if snapshotRequest?.episodeID != openBody { snapshotRequest = nil }
    }
    .onChange(of: canvasPlot, initial: true) { _, plot in
      guard role == .design, let saver = model?.canvasSaver else { return }
      let previous = canvasChain
      canvasChain = Task {
        await previous?.value
        if let plot { await saver.open(plot) } else { await saver.close() }
      }
    }
    // A trashed (or ⌘Z-removed) document closes.
    .onChange(of: model.map { [$0.project.lore, $0.project.plots] }) {
      guard let openDocument, model?.shelf(of: openDocument) == nil else { return }
      self.openDocument = nil
    }
    .onChange(of: project.episodes.map(\.id)) { old, new in
      (selection, marked) = Self.afterListChange(selection: selection, marked: marked, old: old, new: new) {
        EpisodeViewStates.shared.lastOpened(among: new) ?? new.first
      }
    }
    // Finish pending saves on window close (a Task retains the saver, so saving completes even after the window is gone).
    // Text changed outside the app was loaded without asking; say so, with the way back to the text it replaced.
    .onChange(of: saver?.lastReload) { _, reload in
      guard let reload, reload.episodeID == openBody, snapshotBrowser == nil else { return }
      guard let snapshot = reload.snapshot else {
        toasts.show("바깥에서 고친 글을 불러왔어요. 그 전 글은 스냅샷으로 남기지 못했어요", systemImage: Toast.failureImage)
        return
      }
      toasts.show(
        "바깥에서 고친 글을 불러왔어요", systemImage: "arrow.down.doc",
        action: .init(title: "그 전과 비교") { if openBody == reload.episodeID { showSnapshots(preferring: snapshot.id) } },
        duration: .seconds(6))
    }
    .onChange(of: appearsActive, initial: true) { becameActive() }
    .onDisappear { windowClosed() }
  }

  private func becameActive() {
    guard appearsActive, let model else { return }
    switch role {
    case .writing:
      ActiveWorkspace.shared.activate(model, undoManager: undoManager)
      // Bodies or pictures may have changed outside the app meanwhile (no-op while the picture panel is closed).
      model.imageUsage.rescan(texts: model.autosaver.searchTexts())
    case .design:
      // The canvas may have been changed on another device meanwhile (C5).
      Task { await model.canvasSaver.checkDisk() }
    }
  }

  private func windowClosed() {
    guard let model, let saver else { return }
    if role == .writing { ActiveWorkspace.shared.deactivate(model) }
    // Leave snapshot and save start now while the editor still exists; only waiting for completion is in the Task.
    saver.startFinishing()
    let role = role
    Task {
      if role == .design { await model.canvasSaver.close() }
      await Self.finishClosing(model, saver: saver)
    }
  }

  private var sidebarHidden: Binding<Bool> {
    Binding(
      get: { columnVisibility == .detailOnly },
      set: { hidden in withAnimation(sidebarAnimation) { columnVisibility = hidden ? .detailOnly : .all } })
  }

  private func toggleSidebar() {
    withAnimation(sidebarAnimation) { columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly }
  }

  /// With reduce motion on, the sidebar opens and closes at once (DESIGN.md ch.6).
  private var sidebarAnimation: Animation? { reduceMotion ? nil : .default }

  /// Sidebar slot: the episode list, or the search panel (⇧⌘F).
  @ViewBuilder
  private var sidebar: some View {
    if showingSearch, let search, let replace {
      SearchPanel(
        search: search, replace: replace, episodes: project.episodes, focusRequest: searchFocusRequest,
        measuredInset: $searchInset,
        onReveal: { target in
          // Results are re-searched when the episode list changes, but a result clicked before that finishes may point at a deleted episode.
          guard project.episodes.contains(where: { $0.id == target.episodeID }) else { return }
          selection = target.episodeID
          reveal = target
          if target.keepsFocus { searchReturnsFocus = true }
        },
        onReplaced: { report in
          let first = replace.finished?.replaced.first
          toasts.show(
            ProjectReplace.summary(of: report),
            action: first.map { entry in .init(title: "바꾼 곳 보기") { showReplaced(entry) } },
            secondAction: report.count > 0 ? .init(title: "되돌리기") { beginRevert() } : nil,
            duration: report.count > 0 ? .seconds(5) : nil)
          if report.count > 0 { registerReplaceUndo(replace) }
          search.refresh()
        },
        onShowReplaced: { showReplaced($0) },
        onClose: { closeSearch() })
    } else if role == .design {
      VStack(spacing: 0) {
        documentShelf(.lore).layoutPriority(1)
        documentShelf(.plots).padding(.top, 10).layoutPriority(1)
        Spacer(minLength: 0)
      }
    } else {
      SidebarSections {
        episodeList
      } images: {
        if let model {
          ImagePanelHost(
            model: model, inset: listInset ?? TrafficLightOffsetReader.contentInset(for: nil), toasts: toasts,
            undoManager: undoManager, onReveal: { revealImage($0, $1) },
            onUndoCommand: { requestUndo(isRedo: $0) })
        }
      }
    }
  }

  private func documentShelf(_ shelf: DocumentShelf) -> some View {
    DocumentShelfHost(
      shelf: shelf, model: model,
      previewItems: shelf == .lore ? (previewProject?.lore ?? []) : (previewProject?.plots ?? []),
      inset: listInset ?? TrafficLightOffsetReader.contentInset(for: nil), toasts: toasts, undoManager: undoManager,
      openDocument: openDocument,
      onOpen: { id in
        guard openDocument != id else { return }
        show(document: id)
        focusEditorWhenShown = id.bodyID
      },
      onUndoCommand: { requestUndo(isRedo: $0) })
  }

  /// Brings the writing window forward on the episode; it reopens where the caret was last left there (decision 91).
  private func openManuscript(_ id: EpisodeID) {
    guard let model, let url = OpenProjects.shared.models.first(where: { $0.value === model })?.key else { return }
    model.manuscriptRequest = ManuscriptRequest(episodeID: id)
    openWindow(id: AppScene.workspace, value: url)
  }

  /// Go to a picture line from the picture panel. Same path as a search result, matching the line as written.
  private func revealImage(_ episodeID: EpisodeID, _ occurrence: ImageUsage.Occurrence) {
    guard project.episodes.contains(where: { $0.id == episodeID }) else { return }
    selection = episodeID
    reveal = TextReveal(
      episodeID: episodeID, location: occurrence.range.location, length: occurrence.range.length,
      query: occurrence.line, caseSensitive: true, besideMatch: true)
  }

  private var episodeList: some View {
    EpisodeList(
      episodes: project.episodes,
      groups: project.groups,
      selection: $selection,
      marked: $marked,
      measuredInset: $listInset,
      naming: $naming,
      onName: { finishNaming($0, $1) },
      onRename: model == nil ? nil : { beginRename($0) },
      onBatchRename: model == nil ? nil : { batchRenaming = .init(episodeIDs: $0) },
      onTrash: model == nil ? nil : { trashing = $0 },
      onSetGoal: model == nil ? nil : { beginSetGoal($0) },
      onAddAfter: model == nil ? nil : { id in addEpisode(after: id) },
      onMove: model == nil ? nil : { source, destination in
        Task {
          await model?.moveEpisodes(
            rows: source, before: destination, collapsed: EpisodeList.collapsedGroups(collapsedText),
            undoManager: undoManager)
        }
      },
      onGroup: model == nil ? nil : { beginGrouping($0) },
      onUngroup: model == nil ? nil : { group in Task { await model?.ungroup(group, undoManager: undoManager) } },
      onRenameGroup: model == nil ? nil : { beginRenamingGroup($0) },
      onAddToGroup: model == nil ? nil : { ids, group in
        Task { await model?.addEpisodes(ids, to: group, undoManager: undoManager) }
      },
      onUndoCommand: model == nil ? nil : { requestUndo(isRedo: $0) },
      countBox: model.map { model in { model.countBox(for: $0) } })
  }

  /// Selection after the episode list changes (trash, ⌘Z, outside edits). If the viewed episode vanished, the one at the same position (or above);
  /// if nothing is selected but the list isn't empty (last episode restored with ⌘Z), `fallback`. A multi-selection keeps only remaining episodes.
  static func afterListChange(
    selection: EpisodeID?, marked: Set<EpisodeID>, old: [EpisodeID], new: [EpisodeID],
    whenNothingSelected fallback: () -> EpisodeID?
  ) -> (selection: EpisodeID?, marked: Set<EpisodeID>) {
    let remaining = marked.intersection(new)
    guard let current = selection else { return (new.isEmpty ? nil : fallback(), remaining) }
    guard !new.contains(current) else { return (current, remaining) }
    let oldIndex = old.firstIndex(of: current) ?? 0
    return (new.isEmpty ? nil : new[min(oldIndex, new.count - 1)], remaining)
  }

  // MARK: - Episode groups

  private func beginGrouping(_ ids: Set<EpisodeID>) {
    guard !ids.isEmpty else { return }
    groupTitle = ""
    grouping = ids
  }

  private func beginRenamingGroup(_ group: GroupID) {
    naming = EpisodeNaming(target: .group(group))
  }

  private var groupingTitle: String {
    (grouping?.count ?? 0) > 1 ? "\(grouping?.count ?? 0)개 회차 묶기" : "묶기"
  }

  private var isGrouping: Binding<Bool> {
    Binding(get: { grouping != nil }, set: { if !$0 { grouping = nil } })
  }

  private func commitGrouping() {
    let title = groupTitle
    if let ids = grouping {
      Task { await model?.groupEpisodes(ids, title: title, undoManager: undoManager) }
    }
    grouping = nil
  }

  private func openSearch() {
    guard let model, snapshotBrowser == nil else { return }
    if search == nil {
      let autosaver = model.autosaver
      search = ProjectSearch(
        store: model.store, episodeIDs: { model.episodes.map(\.id) }, texts: { autosaver.searchTexts() })
      replace = ProjectReplace(
        store: model.store, autosaver: autosaver, episodeIDs: { model.episodes.map(\.id) },
        recordCount: { model.recordCount($0, for: $1) })
    }
    if let phrase = model.autosaver.selectedPhrase() { search?.query = phrase }
    if !showingSearch { searchReturnsFocus = model.autosaver.yieldFocus() }
    // The search panel appears in the sidebar slot, so with the sidebar hidden it must be shown.
    if columnVisibility == .detailOnly { columnVisibility = .all }
    showingSearch = true
    searchFocusRequest += 1
  }

  private func closeSearch() {
    showingSearch = false
    if searchReturnsFocus { model?.autosaver.regainFocus() }
    searchReturnsFocus = false
  }

  /// One editor for episodes and documents alike: the same view switching bodies keeps the leave-save path that
  /// copies the old body from the still-attached editor. Separate branches would build a new editor and drop the old one first.
  @ViewBuilder
  private var detail: some View {
    if let model, canvasPlot != nil {
      CanvasPane(
        saver: model.canvasSaver, plotTitle: designTitle, toasts: toasts,
        episodeLinks: CanvasEpisodeLinks(project.episodes),
        followedEpisode: followsWriting ? model.writingEpisode : nil,
        onOpenEpisode: { openManuscript($0) })
    } else if let model, let id = openBody {
      EpisodeEditorPane(
        autosaver: role == .design ? model.documentAutosaver : model.autosaver, counter: model.counter, episodeID: id,
        goal: project.episodes.first { $0.id == id }?.goal ?? 0,
        // Counts aren't read in body (reading them would recompute the whole workspace on every count change).
        knownCount: { openDocument == nil ? model.countBox(for: id).value : nil },
        reveal: reveal,
        onShown: { episodeShown($0) },
        onNotice: { toasts.show($0, systemImage: Toast.failureImage) },
        onImagesAdded: {
          model.addImageNames($0)
          model.imageUsage.refreshFiles()
        },
        onEditImage: { bodyImageEdit = BodyImageEdit(fileName: $0, place: $1) },
        onImageLinesChanged: { id, occurrences in
          // The picture panel counts episodes only; a document's picture lines are found by the file scan.
          guard model.project.episodes.contains(where: { $0.id == id }) else { return }
          model.imageUsage.update(id, occurrences: occurrences)
        })
    } else if role == .design {
      Text(model == nil ? "" : "왼쪽에서 자료나 플롯을 골라 주세요.")
        .font(.system(size: 13))
        .foregroundStyle(.mutedInk)
    } else if project.episodes.isEmpty {
      EmptyStateView(message: "첫 회차를 추가해 주세요.", buttonTitle: "새 회차", action: model == nil ? nil : { addEpisode(after: nil) })
    } else {
      Color.clear
    }
  }

  // MARK: - Episode commands

  private var actions: WorkspaceActions {
    // While the snapshot panel is open, commands that change body or title are blocked. The panel's "current" is the body and title at open time.
    let panelOpen = snapshotBrowser != nil
    guard role == .writing else {
      return WorkspaceActions(
        saveNow: model.map { model in { saveNow(model) } },
        saveWithSnapshot: model.map { model in { saveWithSnapshot(model) } },
        takeSnapshot: openBody == nil || panelOpen ? nil : { takeSnapshot() },
        showSnapshots: openBody == nil || panelOpen ? nil : { showSnapshots() },
        toggleSidebar: toggleSidebar,
        isSidebarVisible: columnVisibility != .detailOnly)
    }
    return WorkspaceActions(
      addEpisode: { addEpisode(after: selection) },
      renameSelected: panelOpen ? nil : selection.map { id in { beginRename(id) } },
      trashSelected: selection.map { id in { trashing = id } },
      trashTitle: trashMenuTitle,
      setGoalSelected: selection.map { id in { beginSetGoal(id) } },
      selectPrevious: neighbor(step: -1),
      selectNext: neighbor(step: 1),
      moveUp: stepMove(-1),
      moveDown: stepMove(1),
      saveNow: model.map { model in { saveNow(model) } },
      saveWithSnapshot: model.map { model in { saveWithSnapshot(model) } },
      takeSnapshot: openBody == nil || snapshotBrowser != nil ? nil : { takeSnapshot() },
      showSnapshots: openBody == nil || snapshotBrowser != nil ? nil : { showSnapshots() },
      showSearch: panelOpen ? nil : { openSearch() },
      revertReplace: !panelOpen && replace?.history.isEmpty == false ? { beginRevert() } : nil,
      groupMarked: selection == nil ? nil : { beginGrouping(marked.isEmpty ? Set([selection].compactMap { $0 }) : marked) },
      ungroupSelected: selection.flatMap { id in project.episodes.first { $0.id == id }?.group }.map { group in
        { Task { await model?.ungroup(group, undoManager: undoManager) } }
      },
      cleanUpImages: model == nil ? nil : { cleaningImages = true },
      serialExport: model == nil || project.episodes.isEmpty ? nil : { exportingRange = initialExportRange() },
      toggleSidebar: toggleSidebar,
      isSidebarVisible: columnVisibility != .detailOnly)
  }

  /// Command moving to the visible episode before (-1) / after (+1) the selected one (skipping collapsed groups). nil if none.
  /// Menu previous/next episode follows project order. Going into a collapsed group makes the sidebar expand it (EpisodeList.show).
  /// Sidebar ↑↓ follows only visible rows (EpisodeList.move).
  private func neighbor(step: Int) -> (() -> Void)? {
    let episodes = project.episodes
    guard let selection, let index = episodes.firstIndex(where: { $0.id == selection }),
      episodes.indices.contains(index + step)
    else { return nil }
    let id = episodes[index + step].id
    return { self.selection = id }
  }

  /// Menu "위로 / 아래로 옮기기" for the selected episode. nil (dimmed) when that step changes nothing.
  private func stepMove(_ step: Int) -> (() -> Void)? {
    guard let model, let selection else { return nil }
    let collapsed = EpisodeList.collapsedGroups(collapsedText)
    let list = EpisodeGrouping.List(episodes: project.episodes, groups: project.groups)
    guard EpisodeGrouping.step(selection, by: step, in: list, collapsed: collapsed) != nil else { return nil }
    return { Task { await model.stepEpisode(selection, by: step, collapsed: collapsed, undoManager: undoManager) } }
  }

  private var isExporting: Binding<Bool> {
    Binding(get: { exportingRange != nil }, set: { if !$0 { exportingRange = nil } })
  }

  /// The marked episodes' span, else the open one.
  private func initialExportRange() -> ClosedRange<Int> {
    let numbers = project.episodes.enumerated()
      .filter { marked.contains($0.element.id) || (marked.isEmpty && $0.element.id == selection) }
      .map { $0.offset + 1 }
    guard let low = numbers.min(), let high = numbers.max() else { return 1...1 }
    return low...high
  }

  private func exportSerial(_ range: ClosedRange<Int>, format: SerialExporter.Format, model: ProjectModel) {
    Task {
      let plan: SerialExport.Plan
      do {
        plan = try await model.serialExportPlan(numbers: range)
      } catch {
        toasts.show(error.localizedDescription, systemImage: Toast.failureImage)
        return
      }
      guard plan.missing.isEmpty || SystemDialogs.confirmMissingPictures(plan.missing.map(\.label)),
        let destination = SystemDialogs.askExportFolder()
      else { return }
      let layout = model.store.layout
      let result = await Task.detached(priority: .userInitiated) {
        Result { () throws(SerialExporter.Failure) in
          try SerialExporter.write(plan, layout: layout, to: destination, format: format)
        }
      }.value
      switch result {
      case .success(let url):
        toasts.show(
          "연재용으로 내보냈어요", systemImage: "square.and.arrow.up",
          action: Toast.Action(title: "Finder에서 보기") { SystemDialogs.revealInFinder(url) })
      case .failure(let failure):
        toasts.show(failure.notice, systemImage: Toast.failureImage)
      }
    }
  }

  private func trashUnusedImages(_ files: [String], model: ProjectModel) {
    Task {
      let result = await model.trashImages(files, actionName: ImageCleanupSheet.actionName, undoManager: undoManager)
      // The editor keeps its own undo, so ⌘Z there never reaches this; the toast is the way back.
      toasts.show(
        ImageCleanupSheet.notice(result), systemImage: result.moved > 0 ? "trash" : Toast.failureImage,
        action: result.moved == 0 ? nil : .init(title: "되돌리기") {
          if undoManager?.undoActionName == ImageCleanupSheet.actionName { undoManager?.undo() }
        })
    }
  }

  private func addEpisode(after id: EpisodeID?) {
    guard let model else { return }
    Task {
      do {
        let new = try await model.addEpisode(after: id, undoManager: undoManager)
        selection = new
        // Name it right away in its row (PLAN ch.18 #13); ↩ or esc goes on to writing in the editor.
        if columnVisibility != .detailOnly { beginRename(new, thenEditor: true) }
      } catch {
        alertMessage = "새 회차를 만들지 못했어요. \((error as? ProjectError)?.userMessage ?? error.localizedDescription)"
      }
    }
  }

  /// ⌘S. No toast for autosave (SPEC ch.5); "저장했어요" only when pressed manually and successful.
  /// Failures and external-change conflicts are already reported by the status bar and dialogs, so no toast.
  private func saveNow(_ model: ProjectModel) {
    Task {
      guard let saver else { return }
      await saver.flush()
      let hasConflict = openBody.map { saver.conflicts[$0] != nil } ?? false
      if saver.status == .idle, !hasConflict {
        toasts.show("저장했어요")
      }
    }
  }

  /// Snapshot on save (⌘S when enabled in Settings). No snapshot if saving fails (the status bar reports the failure).
  /// If the text equals the last snapshot, just "저장했어요" without a snapshot.
  private func saveWithSnapshot(_ model: ProjectModel) {
    Task {
      guard let saver else { return }
      await saver.flush()
      let hasConflict = openBody.map { saver.conflicts[$0] != nil } ?? false
      guard saver.status == .idle, !hasConflict else { return }
      do {
        if let snapshot = try await saver.takeManualSnapshot(skipIfUnchanged: true) {
          toasts.show("스냅샷 저장됨", action: memoAction(for: snapshot))
        } else {
          toasts.show("저장했어요")
        }
      } catch {
        alertMessage = "저장은 했지만 스냅샷을 찍지 못했어요. \((error as? ProjectError)?.userMessage ?? error.localizedDescription)"
      }
    }
  }

  private func memoAction(for snapshot: Snapshot) -> Toast.Action {
    Toast.Action(title: "메모 달기") {
      memoText = ""
      memoTarget = snapshot
    }
  }

  /// Finish saving first, snapshot, then show the toast. The memo field appears only when "메모 달기" is pressed (to interrupt writing less).
  private func takeSnapshot() {
    guard let saver else { return }
    Task {
      do {
        guard let snapshot = try await saver.takeManualSnapshot() else { return }
        toasts.show("스냅샷을 찍었어요", action: memoAction(for: snapshot))
      } catch {
        alertMessage = "스냅샷을 찍지 못했어요. \((error as? ProjectError)?.userMessage ?? error.localizedDescription)"
      }
    }
  }

  /// Before opening the panel, end editor composition and release focus. The current body is copied once here.
  private func showSnapshots(preferring preferredID: String? = nil) {
    guard let model, let id = openBody, snapshotBrowser == nil, let editor = saver?.beginPanel() else { return }
    editorHadFocus = editor.hadFocus
    let browser = SnapshotBrowser(
      store: model.store, episodeID: id, currentText: editor.text, currentTitle: model.bodyTitle(id),
      preferredID: preferredID)
    snapshotBrowser = browser
    // A toast would sit half under the panel; the panel itself offers what it offered (a memo per snapshot).
    toasts.dismiss()
    Task { await browser.load() }
  }

  // MARK: - Revert replace all (PLAN ch.14 #5)

  /// Open the revert sheet (toast, Edit menu, ⌘Z in sidebar/search panel). Operations that changed just one episode revert directly without a sheet.
  private func beginRevert() {
    guard let replace, revertSession == nil else { return }
    Task {
      guard let found = await replace.latestUndoable() else {
        toasts.show("되돌릴 곳이 없어요", systemImage: "arrow.uturn.backward")
        return
      }
      if found.record.entries.count == 1 {
        performRevert(found.record, Set(found.candidates.map(\.id)))
      } else {
        revertSession = RevertSession(found, replace: replace)
      }
    }
  }

  private func performRevert(_ record: ProjectReplace.Record, _ ids: Set<EpisodeID>) {
    guard let replace else { return }
    Task {
      let report = await replace.revert(record, ids)
      // The search panel's "N곳을 바꿨어요" no longer holds, so clear it and search again on the current text.
      replace.clearFinished()
      toasts.show(
        ProjectReplace.summary(of: report, redo: false), systemImage: "arrow.uturn.backward",
        action: replace.reverted == nil ? nil : .init(title: "다시 바꾸기") { redoReplace() },
        duration: .seconds(5))
      search?.refresh()
    }
  }

  private func redoReplace() {
    guard let replace else { return }
    Task {
      guard let report = await replace.redo() else { return }
      replace.clearFinished()
      toasts.show(ProjectReplace.summary(of: report, redo: true))
      search?.refresh()
    }
  }

  /// Also recorded in the window's undo history: ⌘Z in the sidebar/search panel opens the revert sheet in order with episode actions.
  /// After the sheet opens, redo replace stays in the redo slot (does nothing if no episodes were reverted).
  private func registerReplaceUndo(_ replace: ProjectReplace) {
    guard let undoManager else { return }
    undoManager.registerUndo(withTarget: replace) { replace in
      MainActor.assumeIsolated {
        beginRevert()
        registerReplaceRedo(replace)
      }
    }
    undoManager.setActionName(ProjectReplace.actionName)
  }

  private func registerReplaceRedo(_ replace: ProjectReplace) {
    guard let undoManager else { return }
    undoManager.registerUndo(withTarget: replace) { replace in
      MainActor.assumeIsolated {
        redoReplace()
        registerReplaceUndo(replace)
      }
    }
    undoManager.setActionName(ProjectReplace.actionName)
  }

  /// Replaced-episodes list (or the toast's "바꾼 곳 보기"): go to that episode and open the snapshot panel with `바꾸기 전` preselected.
  /// The panel compares with the current body, so after moving episodes it opens once that body is loaded in the editor (`onShown`).
  private func showReplaced(_ entry: ProjectReplace.Report.Episode) {
    guard project.episodes.contains(where: { $0.id == entry.id }) else { return }
    closeSnapshots()
    let request = SnapshotRequest(episodeID: entry.id, preferredID: entry.before?.id)
    if selection == entry.id, model?.autosaver.episodeID == entry.id {
      showSnapshots(preferring: request.preferredID)
    } else {
      snapshotRequest = request
      selection = entry.id
    }
  }

  private func episodeShown(_ id: EpisodeID) {
    if focusEditorWhenShown == id, openBody == id {
      focusEditorWhenShown = nil
      saver?.regainFocus()
    }
    guard let request = snapshotRequest, request.episodeID == id, openBody == id else { return }
    snapshotRequest = nil
    showSnapshots(preferring: request.preferredID)
  }

  private func closeSnapshots() {
    guard let browser = snapshotBrowser else { return }
    browser.cancel()
    snapshotBrowser = nil
    saver?.endPanel(hadFocus: editorHadFocus)
  }

  /// Restore to the chosen snapshot and close the panel. The caret returns to the editor and "취소" appears in the status bar.
  private func restoreSnapshot() {
    guard let model, let saver, let browser = snapshotBrowser else { return }
    Task {
      let restored = await browser.restoreSelected(with: saver) { title in
        await model.renameEpisodes([browser.episodeID: title], reason: .restore, undoManager: undoManager)
        toasts.show("제목도 되돌렸어요", systemImage: "arrow.uturn.backward")
      }
      guard restored, snapshotBrowser === browser else { return }
      // The restored body no longer matches the search panel's last result ("N곳을 바꿨어요", matched lines).
      replace?.clearFinished()
      search?.refresh()
      browser.cancel()
      snapshotBrowser = nil
      saver.endPanel(hadFocus: true)
    }
  }

  private var designTitle: String {
    guard let openDocument, let model else { return "설계" }
    let title = model.bodyTitle(openDocument.bodyID)
    return title.isEmpty ? "제목 없음" : title
  }

  private var selectedEpisodeLabel: String {
    if let openDocument, let model { return model.bodyTitle(openDocument.bodyID).isEmpty ? "제목 없음" : model.bodyTitle(openDocument.bodyID) }
    guard let selection, let index = project.episodes.firstIndex(where: { $0.id == selection }) else { return "" }
    return EpisodeLabel.text(number: index + 1, title: project.episodes[index].title)
  }

  private var snapshotPanelTitle: String {
    guard let id = snapshotBrowser?.episodeID, let index = project.episodes.firstIndex(where: { $0.id == id }) else {
      if let id = snapshotBrowser?.episodeID, let model, !model.bodyTitle(id).isEmpty { return "스냅샷 · \(model.bodyTitle(id))" }
      return "스냅샷"
    }
    let title = project.episodes[index].title
    return "스냅샷 · \(EpisodeLabel.text(number: index + 1, title: title))"
  }

  private func commitMemo() {
    guard let model, let snapshot = memoTarget else { return }
    memoTarget = nil
    let store = model.store
    let memo = memoText
    Task {
      do {
        try await Task.detached { try store.writeMemo(memo, for: snapshot) }.value
      } catch {
        alertMessage = "메모를 남기지 못했어요. 스냅샷은 남아 있어요."
      }
    }
  }

  private func beginRename(_ id: EpisodeID, thenEditor: Bool = false) {
    naming = EpisodeNaming(target: .episode(id), thenEditor: thenEditor)
  }

  private func renameBatch(_ ids: Set<EpisodeID>, by rule: EpisodeTitleBatch.Rule) {
    guard let model else { return }
    Task {
      let outcome = await model.renameEpisodes(ids, by: rule, undoManager: undoManager)
      guard outcome.renamed > 0 else { return }
      var message = "\(outcome.renamed.formatted())개 회차 이름을 바꿨어요"
      if outcome.unsnapshotted > 0 { message += " · \(outcome.unsnapshotted.formatted())개는 스냅샷을 못 남겼어요" }
      // If another action reached the top of the undo stack meanwhile, don't undo it.
      toasts.show(
        message,
        action: .init(title: "되돌리기") {
          if undoManager?.undoActionName == ProjectModel.renameActionName(count: outcome.renamed) { undoManager?.undo() }
        },
        duration: .seconds(5))
    }
  }

  /// `title` nil = esc. An unchanged name leaves no undo step.
  private func finishNaming(_ naming: EpisodeNaming, _ title: String?) {
    defer { if naming.thenEditor { saver?.regainFocus() } }
    guard let model, let title else { return }
    switch naming.target {
    case .episode(let id):
      guard model.episode(id)?.title != title else { return }
      Task { await model.renameEpisodes([id: title], reason: .single, undoManager: undoManager) }
    case .group(let group):
      guard project.groups.first(where: { $0.id == group })?.title != title, !title.isEmpty else { return }
      Task { await model.renameGroup(group, to: title, undoManager: undoManager) }
    }
  }

  private func beginSetGoal(_ id: EpisodeID) {
    goalText = String(model?.episode(id)?.goal ?? 5_000)
    settingGoal = id
  }

  // MARK: - Sidebar undo confirmation

  /// Sidebar undo confirmation. Split out because the body was too long for the compiler to type-check at once.
  private var undoConfirmationDialog: UndoConfirmationDialog {
    UndoConfirmationDialog(pending: $pendingUndo, stopAsking: $stopAskingUndo, perform: performUndo)
  }

  struct PendingUndo {
    let isRedo: Bool
    let actionName: String

    var title: String {
      let name = actionName.isEmpty ? "마지막 작업" : actionName
      let quoted = actionName.isEmpty ? name : "\"\(name)\""
      return isRedo ? "\(quoted)\(Self.objectParticle(name)) 다시 실행할까요?" : "\(quoted)\(Self.objectParticle(name)) 되돌릴까요?"
    }

    /// The same window history holds list moves, canvas edits, picture swaps (which rewrite episodes) and goals,
    /// so the message promises only what holds for all of them (B-005).
    var message: String {
      isRedo ? "다시 실행한 뒤에도 ⌘Z로 되돌릴 수 있어요." : "되돌린 뒤에도 ⇧⌘Z로 다시 실행할 수 있어요."
    }

    /// "을" if the last character has a final consonant, otherwise "를". E.g. 이름 변경을, 새 회차를
    static func objectParticle(_ word: String) -> String {
      guard let last = word.unicodeScalars.last, (0xAC00...0xD7A3).contains(last.value) else { return "을" }
      return (last.value - 0xAC00) % 28 == 0 ? "를" : "을"
    }
  }

  /// Do nothing if there's nothing to undo. Revert directly if the confirmation is resting.
  private func requestUndo(isRedo: Bool) {
    guard let undoManager, isRedo ? undoManager.canRedo : undoManager.canUndo else { return }
    let pending = PendingUndo(isRedo: isRedo, actionName: isRedo ? undoManager.redoActionName : undoManager.undoActionName)
    // For replace all, the revert sheet replaces the confirmation.
    if UndoConfirmation.isPaused() || pending.actionName == ProjectReplace.actionName {
      performUndo(pending)
    } else {
      stopAskingUndo = false
      pendingUndo = pending
    }
  }

  private func performUndo(_ pending: PendingUndo) {
    pendingUndo = nil
    if stopAskingUndo { UndoConfirmation.pause() }
    if pending.isRedo { undoManager?.redo() } else { undoManager?.undo() }
  }

  /// Accept digits only (commas and "자" ignored). Don't change for ≤ 0 or non-numbers.
  /// With `alsoForNewEpisodes`, also set the project default goal (project.json) to the same value. Chosen in the same dialog to avoid more menu items.
  private func commitGoal(alsoForNewEpisodes: Bool) {
    guard let model, let id = settingGoal else { return }
    settingGoal = nil
    guard let goal = Int(goalText.filter(\.isNumber)), goal > 0 else { return }
    // Both undo records must be registered in the same turn so one ⌘Z reverts both.
    Task {
      if alsoForNewEpisodes { model.setDefaultEpisodeGoal(goal, undoManager: undoManager) }
      await model.setGoal(id, to: goal, undoManager: undoManager)
    }
  }

  /// Finish pending saves on window close. Ask if a manuscript or the episode list ultimately couldn't be written.
  static func finishClosing(
    _ model: ProjectModel, saver: EpisodeAutosaver,
    retryProjectSave: @MainActor () -> Bool = SystemDialogs.retryProjectSaveOnClose
  ) async {
    await saver.finish()
    await model.saveCountsNow()
    rescueUnsaved(model, saver: saver)
    // If the episode list (project.json) ultimately failed, ask whether to retry as at quit. Closing without asking would silently lose list changes.
    while model.autosaver.hasProjectWork(), retryProjectSave() {
      await model.finishProjectSaves()
    }
  }

  /// If unsaved manuscripts remain after closing the window, ask whether to export elsewhere.
  /// If not exported, retain the saver so quit can ask again (if it vanished with the window, the manuscript would vanish too).
  private static func rescueUnsaved(_ model: ProjectModel, saver autosaver: EpisodeAutosaver) {
    // Episodes intact in a conflict snapshot aren't manuscripts to export (same criterion as quit).
    guard autosaver.hasUnprotectedChanges else { return }
    // The project model vanishes with the window, so grab the title now.
    let documents = DocumentTree.documents(in: model.project.lore + model.project.plots)
    let titles = Dictionary(
      model.episodes.map { ($0.id, $0.title) } + documents.map { ($0.id.bodyID, $0.title) },
      uniquingKeysWith: { first, _ in first })
    autosaver.episodeTitle = { titles[$0] ?? "" }
    if SystemDialogs.offerRescueOnClose(autosaver.unsavedManuscripts()) {
      autosaver.markRescued()
    } else {
      AutosaverRegistry.shared.keepAlive(autosaver)
    }
  }

  private func commitTrash() {
    guard let model, let id = trashing else { return }
    trashing = nil
    let episodes = project.episodes
    let index = episodes.firstIndex { $0.id == id }
    let name = index.map { EpisodeLabel.text(number: $0 + 1, title: episodes[$0].title, quoted: true) } ?? ""
    Task {
      do {
        try await model.trashEpisode(id, undoManager: undoManager)
        // Sidebar ⌘Z is the only other way back, and from the editor ⌘Z undoes typing instead.
        toasts.show(
          "\(KoreanParticle.attach(.objectMarker, to: name)) 휴지통으로 옮겼어요", systemImage: "trash",
          action: .init(title: "되돌리기") {
            if undoManager?.undoActionName == ProjectModel.trashActionName { undoManager?.undo() }
          },
          duration: .seconds(5))
        // If the deleted episode was being viewed, move to the one right below (or above).
        if selection == id, let index {
          let remaining = model.episodes
          selection = remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)].id
        }
      } catch {
        alertMessage = "휴지통으로 옮기지 못해 지우지 않았어요. \(error.localizedDescription)"
      }
    }
  }

  /// Trash applies only to the current episode, so with multiple selected the menu title says so (grouping applies to all selected).
  private var trashMenuTitle: String? {
    guard marked.count > 1, let selection, let index = project.episodes.firstIndex(where: { $0.id == selection }) else {
      return nil
    }
    return "지금 회차(\(index + 1)화)만 휴지통으로 이동…"
  }

  private var trashTitle: String {
    guard let id = trashing, let index = project.episodes.firstIndex(where: { $0.id == id }) else { return "" }
    let title = project.episodes[index].title
    let name = EpisodeLabel.text(number: index + 1, title: title, quoted: true)
    return "\(KoreanParticle.attach(.objectMarker, to: name)) 휴지통으로 옮길까요?"
  }

  // MARK: - External-change conflicts

  /// One conflict to ask the user about, fully snapshotted.
  private var readyConflict: EpisodeAutosaver.Conflict? {
    saver?.conflicts.values.first { $0.isReady }
  }

  private var conflictTitle: String {
    guard let id = readyConflict?.episodeID, let index = project.episodes.firstIndex(where: { $0.id == id }) else {
      return "회차 파일이 앱 밖에서 바뀌었어요"
    }
    let title = project.episodes[index].title
    return "\(EpisodeLabel.text(number: index + 1, title: title, quoted: true)) 파일이 앱 밖에서 바뀌었어요"
  }

  private func conflictMessage(_ conflict: EpisodeAutosaver.Conflict) -> String {
    let kept = conflict.snapshot.map { "이 앱에서 쓰던 내용은 스냅샷(\($0.lastPathComponent))으로 남겨 두었어요." }
      ?? "이 앱에서 쓰던 내용을 스냅샷으로 남기지 못했어요. 고르기 전까지 메모리에 들고 있어요."
    let stopped: String? =
      switch conflict.unkept {
      case .app: "이 앱에서 쓴 내용을 스냅샷으로 남기지 못해 바꾸지 않았어요."
      case .disk: "바깥에서 바뀐 내용을 스냅샷으로 남기지 못해 덮어쓰지 않았어요."
      case nil: nil
      }
    let retry = stopped.map { "\n\n\($0) 디스크 공간과 작품 폴더 권한을 확인한 뒤 다시 골라 주세요." } ?? ""
    return "이 앱에서도 고친 내용이 있어서 덮어쓰지 않았어요. \(kept)\n어느 쪽을 쓸까요? 고르지 않은 쪽도 스냅샷으로 남아요."
      + retry
  }

  /// One of the two must be chosen. Just closing makes it reappear.
  private var isShowingConflict: Binding<Bool> {
    Binding(get: { readyConflict != nil }, set: { _ in })
  }

  private var isWritingMemo: Binding<Bool> {
    Binding(get: { memoTarget != nil }, set: { if !$0 { memoTarget = nil } })
  }


  private var isSettingGoal: Binding<Bool> {
    Binding(get: { settingGoal != nil }, set: { if !$0 { settingGoal = nil } })
  }

  private var isTrashing: Binding<Bool> {
    Binding(get: { trashing != nil }, set: { if !$0 { trashing = nil } })
  }

  private var isShowingAlert: Binding<Bool> {
    Binding(
      get: { alertMessage != nil || model?.errorMessage != nil },
      set: { if !$0 { alertMessage = nil; model?.errorMessage = nil } })
  }
}

/// When on, the window background is a translucent material showing what's behind; when off, the system default (opaque) background.
private struct SeeThroughWindowBackground: ViewModifier {
  let isEnabled: Bool

  func body(content: Content) -> some View {
    if isEnabled {
      content.containerBackground(.ultraThinMaterial, for: .window)
    } else {
      content
    }
  }
}

#Preview("빈 작품") {
  WorkspaceView(previewProject: ProjectFile(title: "회귀한 검성은 이번 생에서만큼은 조용히 살고 싶다"))
    .frame(width: 1100, height: 760)
}

#Preview("500회차") {
  WorkspaceView(previewProject: .previewManyEpisodes)
    .frame(width: 1100, height: 760)
}

extension ProjectFile {
  /// 500-episode project for previews and snapshots (no bodies).
  static var previewManyEpisodes: ProjectFile {
    let titles = ["귀환", "비 오는 날", "", "검의 무게", "첫 번째 의뢰", "달빛 아래에서"]
    return ProjectFile(
      title: "달빛 아래 검",
      episodes: (0..<500).map { EpisodeMeta(title: titles[$0 % titles.count], goal: 5_000) })
  }
}

/// Request to open the snapshot panel for an episode chosen in the replaced-episodes list.
private struct SnapshotRequest {
  let episodeID: EpisodeID
  let preferredID: String?
}

/// Sidebar undo confirmation (macOS standard confirmation + "don't ask again" checkbox).
private struct UndoConfirmationDialog: ViewModifier {
  @Binding var pending: WorkspaceView.PendingUndo?
  @Binding var stopAsking: Bool
  let perform: (WorkspaceView.PendingUndo) -> Void

  /// The confirmation is attached to an empty background. `dialogSuppressionToggle` is an environment value, so applying it to the whole workspace
  /// would add "don't ask again" to other confirmations inside it too (replace all, episode name etc.).
  func body(content: Content) -> some View {
    content.background { dialogHost }
  }

  private var dialogHost: some View {
    Color.clear
      .confirmationDialog(
        pending?.title ?? "",
        isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
        titleVisibility: .visible, presenting: pending
      ) { pending in
        // Return goes to Cancel. Revert by click or Tab → Space.
        Button("취소", role: .cancel) { self.pending = nil }
          .keyboardShortcut(.defaultAction)
        Button(pending.isRedo ? "다시 실행" : "되돌리기") { perform(pending) }
      } message: { pending in
        Text(pending.message)
      }
      .dialogSuppressionToggle("다시 묻지 않기", isSuppressed: $stopAsking)
  }
}

enum PlotPage {
  case canvas, memo
}
