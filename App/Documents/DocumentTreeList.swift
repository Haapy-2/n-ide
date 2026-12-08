import NovelCore
import SwiftUI

/// A name being typed in the tree: a new item at a place, or a rename.
enum DocumentNaming {
  case new(TreeItem.Kind, DocumentTree.Place)
  case rename(DocumentID)
}

/// Materials or plot tree in the sidebar (PLAN ch.20 #1). Folders show their contents indented and fold with the chevron or ←→.
/// Click opens a document in the editor (like an episode) or folds a folder; ↑↓ only selects, ↩ opens.
/// Names are typed in the row itself: a renamed row's title turns into a field, a new item shows a field row where it will go.
struct DocumentTreeList<RowMenu: View, BlankMenu: View>: View {
  let items: [TreeItem]
  let inset: CGFloat
  let emptyText: String
  @Binding var selection: DocumentID?
  @Binding var collapsed: Set<DocumentID>
  @Binding var naming: DocumentNaming?
  /// The typed name, trimmed. Not called on esc.
  var onName: (DocumentNaming, String) -> Void = { _, _ in }
  let onOpen: (TreeItem) -> Void
  @ViewBuilder let menu: (TreeItem) -> RowMenu
  /// Right-click on the blank area below the rows
  @ViewBuilder let blankMenu: () -> BlankMenu
  let onUndoCommand: (_ isRedo: Bool) -> Void
  /// Drag to reorder or into a folder. nil in previews.
  var onMove: ((DocumentID, DocumentTree.Place) -> Void)? = nil

  @FocusState private var isFocused: Bool
  /// The list is only as tall as its rows, so the next panel follows right below it.
  @State private var contentHeight: CGFloat?

  /// The not-yet-made item's row while its name is typed. Never stored: it only lives in the shown rows.
  static var draftID: DocumentID { DocumentID(rawValue: "draft") }

  /// Items as shown: with the draft row put in where the new item will go.
  static func shown(_ items: [TreeItem], naming: DocumentNaming?) -> [TreeItem] {
    guard case .new(let kind, let place) = naming else { return items }
    return DocumentTree.inserting(TreeItem(id: draftID, kind: kind), at: place, in: items)
  }

  struct Row: Identifiable {
    let item: TreeItem
    let depth: Int
    var id: DocumentID { item.id }
  }

  /// Visible rows, depth first; contents of collapsed folders are skipped.
  static func rows(_ items: [TreeItem], collapsed: Set<DocumentID>, depth: Int = 0) -> [Row] {
    items.flatMap { item -> [Row] in
      let row = Row(item: item, depth: depth)
      guard item.isFolder, !collapsed.contains(item.id) else { return [row] }
      return [row] + rows(item.children ?? [], collapsed: collapsed, depth: depth + 1)
    }
  }

  /// Where a row dropped before visible row `destination` goes: right after the row above it, or first inside it when that
  /// row is an open folder. Dropping at the very top makes it first at the top level.
  static func dropPlace(
    before destination: Int, rows: [Row], items: [TreeItem], collapsed: Set<DocumentID>
  ) -> DocumentTree.Place {
    guard destination > 0, destination <= rows.count else { return .init(parent: nil, index: 0) }
    let above = rows[destination - 1]
    if above.item.isFolder, !collapsed.contains(above.id) {
      return .init(parent: above.id, index: 0)
    }
    guard let place = DocumentTree.place(of: above.id, in: items) else { return .init(parent: nil, index: 0) }
    return .init(parent: place.parent, index: place.index + 1)
  }

  var body: some View {
    let rows = Self.rows(Self.shown(items, naming: naming), collapsed: collapsed)
    Group {
      if rows.isEmpty {
        Text(emptyText)
          .font(.system(size: 12))
          .foregroundStyle(.mutedInk)
          .padding(.horizontal, inset)
          .frame(maxWidth: .infinity, alignment: .topLeading)
          .padding(.vertical, 6)
          .contentShape(Rectangle())
          .contextMenu { blankMenu() }
      } else {
        list(rows)
      }
    }
  }

  private func list(_ rows: [Row]) -> some View {
    List {
      ForEach(rows) { row in
        let field = nameField(for: row.item)
        DocumentRow(
          item: row.item, depth: row.depth, isCollapsed: collapsed.contains(row.id),
          isSelected: selection == row.id || field != nil, inset: inset, nameField: field, onToggle: { toggle(row.item) })
          .listRowInsets(EdgeInsets())
          .listRowBackground(Color.clear)
          // Off while naming, so clicks place the caret in the field instead of opening the row.
          .gesture(TapGesture().onEnded { open(row.item) }, including: field == nil ? .all : .subviews)
          .accessibilityAction { open(row.item) }
          .contextMenu { menu(row.item) }
      }
      .onMove(perform: onMove.map { onMove in
        { source, destination in
          guard let first = source.first, source.count == 1 else { return }
          onMove(rows[first].id, Self.dropPlace(before: destination, rows: rows, items: items, collapsed: collapsed))
        }
      })
    }
    .environment(\.defaultMinListRowHeight, 0)
    .scrollContentBackground(.hidden)
    .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom }
      action: { contentHeight = $1 }
    .frame(maxHeight: contentHeight ?? .infinity)
    .contextMenu { blankMenu() }
    .focusable()
    .focused($isFocused)
    .focusEffectDisabled()
    // Window undo goes through the workspace's confirmation, as in the episode list.
    .onCommand(Selector(("undo:"))) { onUndoCommand(false) }
    .onCommand(Selector(("redo:"))) { onUndoCommand(true) }
    // List key handlers run before the name field's own, so they step aside while a name is typed.
    .onKeyPress(.upArrow) { naming == nil ? move(by: -1, in: rows) : .ignored }
    .onKeyPress(.downArrow) { naming == nil ? move(by: 1, in: rows) : .ignored }
    .onKeyPress(.leftArrow) { naming == nil ? fold(true, in: rows) : .ignored }
    .onKeyPress(.rightArrow) { naming == nil ? fold(false, in: rows) : .ignored }
    .onKeyPress(.return) {
      guard naming == nil, let row = rows.first(where: { $0.id == selection }) else { return .ignored }
      open(row.item)
      return .handled
    }
  }

  private func nameField(for item: TreeItem) -> InlineNameField? {
    guard let current = naming else { return nil }
    switch current {
    case .rename(let id) where id == item.id: break
    case .new where item.id == Self.draftID: break
    default: return nil
    }
    return InlineNameField(
      initial: item.title,
      onCommit: { title in
        naming = nil
        onName(current, title)
        isFocused = true
      },
      onCancel: {
        naming = nil
        isFocused = true
      })
  }

  private func choose(_ id: DocumentID) {
    selection = id
    isFocused = true
  }

  private func open(_ item: TreeItem) {
    choose(item.id)
    if item.isFolder { toggle(item) } else { onOpen(item) }
  }

  private func toggle(_ item: TreeItem) {
    if collapsed.contains(item.id) { collapsed.remove(item.id) } else { collapsed.insert(item.id) }
  }

  private func move(by offset: Int, in rows: [Row]) -> KeyPress.Result {
    guard !rows.isEmpty else { return .ignored }
    let current = rows.firstIndex { $0.id == selection }
    let next = current.map { min(max($0 + offset, 0), rows.count - 1) } ?? (offset > 0 ? 0 : rows.count - 1)
    choose(rows[next].id)
    return .handled
  }

  /// ← folds an open folder, or goes to the enclosing folder; → opens a folded one.
  private func fold(_ close: Bool, in rows: [Row]) -> KeyPress.Result {
    guard let index = rows.firstIndex(where: { $0.id == selection }) else { return .ignored }
    let row = rows[index]
    if row.item.isFolder, close != collapsed.contains(row.id) {
      toggle(row.item)
      return .handled
    }
    if close, row.depth > 0, let parent = rows[..<index].last(where: { $0.depth == row.depth - 1 }) {
      choose(parent.id)
      return .handled
    }
    return .ignored
  }
}

private struct DocumentRow: View {
  let item: TreeItem
  let depth: Int
  let isCollapsed: Bool
  let isSelected: Bool
  let inset: CGFloat
  var nameField: InlineNameField?
  let onToggle: () -> Void

  var body: some View {
    HStack(spacing: 6) {
      if item.isFolder {
        Button(action: onToggle) {
          Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.mutedInk)
            .rotationEffect(.degrees(isCollapsed ? 0 : 90))
            .frame(width: 12)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isCollapsed ? "펼치기" : "접기")
      } else {
        Color.clear.frame(width: 12, height: 1)
      }
      Image(systemName: Self.symbol(for: item.kind, open: !isCollapsed))
        .font(.system(size: 11))
        .foregroundStyle(.mutedInk)
        .frame(width: 16)
      if let nameField {
        nameField
      } else {
        Text(item.title.isEmpty ? "제목 없음" : item.title)
          .font(.system(size: 13))
          .foregroundStyle(item.title.isEmpty ? AnyShapeStyle(.mutedInk) : AnyShapeStyle(.primary))
          .lineLimit(1)
          .fullTitleHelp(item.title)
      }
      Spacer(minLength: 4)
    }
    .padding(.leading, CGFloat(depth) * 14)
    .padding(.horizontal, inset - 4)
    .padding(.vertical, 5)
    .frame(maxWidth: .infinity, alignment: .leading)
    .rowHighlight(isSelected: isSelected)
    .padding(.vertical, 1)
    .contentShape(Rectangle())
  }

  /// Monochrome symbols (decision 31). A kind from a newer app shows as a plain document.
  static func symbol(for kind: TreeItem.Kind, open: Bool) -> String {
    switch kind {
    case .folder: open ? "folder" : "folder.fill"
    case .character: "person"
    case .world: "globe.asia.australia"
    case .plot: "point.3.connected.trianglepath.dotted"
    default: "doc.text"
    }
  }
}
