import NovelCore
import QuickLook
import SwiftUI

/// Sidebar picture panel list (PLAN ch.19 #8): thumbnail + name + episodes that use it. Built only while the panel is open,
/// and the index runs only while this view exists.
/// Click or ↑↓ only selects, so the body caret stays where the writer was; double-click or ↩ goes to the first place
/// the picture is used, keeping keyboard focus here. Space shows it large.
/// Drag a row into the body for another line pointing at the same file; drop Finder files here to add them without a line.
struct ImagePanel<RowMenu: View>: View {
  let index: ImageUsageIndex
  let project: ProjectLayout
  let inset: CGFloat
  /// Bodies to read instead of files when opening (unsaved text, the open episode).
  let texts: () -> [EpisodeID: String]
  let episodes: [EpisodeID]
  let names: [ImageMeta]
  let onReveal: (EpisodeID, ImageUsage.Occurrence) -> Void
  /// Finder files dropped on the panel (already filtered to pictures).
  let onAddFiles: ([URL]) -> Void
  /// Right-click menu of one row
  @ViewBuilder let menu: (ImageUsage.Row) -> RowMenu
  let onUndoCommand: (_ isRedo: Bool) -> Void

  @State private var selected: String?
  @State private var cache = ImageThumbnailCache()
  @State private var preview: URL?
  @State private var isDropTarget = false
  @FocusState private var isFocused: Bool

  var body: some View {
    Group {
      if index.rows.isEmpty {
        Text(index.isScanning ? "" : "본문에 그림을 넣거나 Finder에서 그림을 끌어 오면 여기에 모여요.")
          .font(.system(size: 12))
          .foregroundStyle(Color.inkMuted)
          .padding(.horizontal, inset)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .padding(.top, 6)
      } else {
        list
      }
    }
    .overlay {
      if isDropTarget {
        RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accent, lineWidth: 2).padding(2)
      }
    }
    .dropDestination(for: URL.self) { urls, _ in
      let pictures = urls.filter { $0.isFileURL && ImageImporter.isImageFile($0) }
      guard !pictures.isEmpty else { return false }
      onAddFiles(pictures)
      return true
    } isTargeted: { isDropTarget = $0 }
    .quickLookPreview($preview, in: previewURLs)
    .onAppear { index.activate(episodes: episodes, names: names, texts: texts()) }
    .onDisappear { index.deactivate() }
    .onChange(of: episodes) { index.listChanged(episodes: episodes, names: names) }
    .onChange(of: names) { index.listChanged(episodes: episodes, names: names) }
  }

  private var list: some View {
    List(index.rows) { row in
      ImagePanelRow(
        row: row, url: project.imageFile(named: row.fileName), cache: cache,
        isSelected: selected == row.fileName, inset: inset)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        // Single-click selection happens at once instead of waiting for double-click detection.
        .onTapGesture(count: 2) { showFirstUse(row) }
        .simultaneousGesture(TapGesture().onEnded { choose(row) })
        .accessibilityAction { showFirstUse(row) }
        .onDrag { dragItem(row) }
        .contextMenu { menu(row) }
    }
    .environment(\.defaultMinListRowHeight, 0)
    .scrollContentBackground(.hidden)
    .focusable()
    .focused($isFocused)
    .focusEffectDisabled()
    // Window undo goes through the workspace's confirmation, as in the episode list.
    .onCommand(Selector(("undo:"))) { onUndoCommand(false) }
    .onCommand(Selector(("redo:"))) { onUndoCommand(true) }
    .onKeyPress(.upArrow) { move(by: -1) }
    .onKeyPress(.downArrow) { move(by: 1) }
    .onKeyPress(.return) {
      guard let selected, let row = index.rows.first(where: { $0.fileName == selected }) else { return .ignored }
      showFirstUse(row)
      return .handled
    }
    .onKeyPress(.space) {
      guard let selected, let row = index.rows.first(where: { $0.fileName == selected }), !row.isMissing else {
        return .ignored
      }
      preview = preview == nil ? project.imageFile(named: row.fileName) : nil
      return .handled
    }
  }

  /// Pictures that exist, in panel order, so ←→ in the preview walks the panel.
  private var previewURLs: [URL] {
    index.rows.filter { !$0.isMissing }.map { project.imageFile(named: $0.fileName) }
  }

  private func choose(_ row: ImageUsage.Row) {
    selected = row.fileName
    isFocused = true
    if preview != nil, !row.isMissing { preview = project.imageFile(named: row.fileName) }
  }

  private func showFirstUse(_ row: ImageUsage.Row) {
    choose(row)
    if let first = row.firstUse { onReveal(first.episodeID, first.occurrence) }
  }

  private func move(by offset: Int) -> KeyPress.Result {
    let rows = index.rows
    guard !rows.isEmpty else { return .ignored }
    let current = selected.flatMap { name in rows.firstIndex { $0.fileName == name } }
    let next = current.map { min(max($0 + offset, 0), rows.count - 1) } ?? (offset > 0 ? 0 : rows.count - 1)
    choose(rows[next])
    return .handled
  }

  /// The picture line as text (`ImageImporter.projectPicture`), never the file. A missing picture has nothing to drag.
  private func dragItem(_ row: ImageUsage.Row) -> NSItemProvider {
    guard !row.isMissing else { return NSItemProvider() }
    return NSItemProvider(object: ImageLine.markdown(fileName: row.fileName) as NSString)
  }
}

private struct ImagePanelRow: View {
  let row: ImageUsage.Row
  let url: URL
  let cache: ImageThumbnailCache
  let isSelected: Bool
  let inset: CGFloat

  var body: some View {
    HStack(spacing: 8) {
      ImageThumbnail(url: url, isMissing: row.isMissing, cache: cache)
      VStack(alignment: .leading, spacing: 1) {
        Text(row.name)
          .font(.system(size: 13))
          .lineLimit(1)
        if row.isMissing {
          Text("찾을 수 없음")
            .font(.system(size: 11))
            .foregroundStyle(Color.inkMuted)
        }
      }
      Spacer(minLength: 4)
      Text(row.usageLabel)
        .font(.system(size: 11).monospacedDigit())
        .foregroundStyle(Color.inkMuted)
    }
    .padding(.horizontal, inset)
    .padding(.vertical, 4)
    .frame(maxWidth: .infinity, alignment: .leading)
    .rowHighlight(isSelected: isSelected)
    .padding(.vertical, 1)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isButton)
  }
}
