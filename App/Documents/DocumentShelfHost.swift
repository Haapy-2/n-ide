import NovelCore
import SwiftUI

/// The materials or plot panel: header with a `+` menu, the tree, and its name prompts and right-click actions.
/// Without a model (previews, snapshots) it only shows `previewItems`.
struct DocumentShelfHost: View {
  let shelf: DocumentShelf
  let model: ProjectModel?
  var previewItems: [TreeItem] = []
  let inset: CGFloat
  let toasts: ToastCenter
  let undoManager: UndoManager?
  /// The document shown in the editor, if it's in this tree. Its row stays highlighted.
  var openDocument: DocumentID?
  var onOpen: (DocumentID) -> Void = { _ in }
  let onUndoCommand: (_ isRedo: Bool) -> Void

  @AppStorage(AppSettingKey.collapsedDocumentFolders) private var collapsedText = ""
  @State private var selection: DocumentID?
  /// Name prompt: a new item of this kind, or renaming this one.
  @State private var naming: Naming?
  @State private var nameText = ""

  private enum Naming {
    case new(TreeItem.Kind)
    case rename(DocumentID)
  }

  private var items: [TreeItem] { model?.documents(shelf) ?? previewItems }

  private var expandedKey: String {
    shelf == .lore ? AppSettingKey.lorePanelExpanded : AppSettingKey.plotPanelExpanded
  }

  private var newKinds: [(kind: TreeItem.Kind, title: String)] {
    switch shelf {
    case .lore: [(.character, "새 인물"), (.world, "새 세계관"), (.document, "새 문서")]
    case .plots: [(.plot, "새 플롯")]
    }
  }

  var body: some View {
    SidebarPanel(
      shelf == .lore ? "자료" : "플롯",
      systemImage: shelf == .lore ? "books.vertical" : "point.3.connected.trianglepath.dotted",
      listEdge: .below,
      expandedKey: expandedKey,
      heightKey: shelf == .lore ? AppSettingKey.lorePanelHeight : AppSettingKey.plotPanelHeight,
      defaultHeight: 180
    ) {
      if model != nil {
        Menu {
          newItems
        } label: {
          Image(systemName: "plus")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.mutedInk)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(shelf == .lore ? "새 자료" : "새 플롯")
      }
    } content: {
      DocumentTreeList(
        items: items, inset: inset,
        emptyText: shelf == .lore
          ? "인물·세계관 같은 설정을 모아 두는 곳이에요. +를 눌러 만들어요." : "이야기 흐름을 짜는 곳이에요. +를 눌러 만들어요.",
        selection: $selection, collapsed: collapsed,
        onOpen: { onOpen($0.id) },
        menu: { rowMenu($0) },
        blankMenu: { if model != nil { newItems } },
        onUndoCommand: onUndoCommand,
        onMove: model == nil ? nil : { id, place in
          model?.moveDocument(id, to: place, in: shelf, undoManager: undoManager)
        })
    }
    .alert(promptTitle, isPresented: isNaming) {
      TextField("제목", text: $nameText)
      Button(isRenaming ? "변경" : "만들기") { commitName() }
      Button("취소", role: .cancel) { naming = nil }
    }
    // The highlight follows what the editor shows: opening an episode or a document of the other tree clears it here.
    .onChange(of: openDocument, initial: true) {
      if let openDocument, DocumentTree.item(openDocument, in: items) != nil {
        selection = openDocument
      } else if let selection, DocumentTree.item(selection, in: items)?.isFolder != true {
        self.selection = nil
      }
    }
    .onChange(of: items) {
      if let selection, DocumentTree.item(selection, in: items) == nil { self.selection = nil }
    }
  }

  @ViewBuilder private var newItems: some View {
    ForEach(newKinds, id: \.kind) { entry in
      Button(entry.title + "…") { beginNew(entry.kind) }
    }
    Divider()
    Button("새 폴더…") { beginNew(.folder) }
  }

  @ViewBuilder private func rowMenu(_ item: TreeItem) -> some View {
    if model != nil {
      newItems
      Divider()
      Button("이름 바꾸기…") { beginRename(item) }
      Button("위로 옮기기") { moveSibling(item, by: -1) }
        .disabled(siblingPlace(item, by: -1) == nil)
      Button("아래로 옮기기") { moveSibling(item, by: 1) }
        .disabled(siblingPlace(item, by: 1) == nil)
      Menu("폴더로 옮기기") {
        Button("맨 위") { model?.moveDocument(item.id, into: nil, in: shelf, undoManager: undoManager) }
          .disabled(DocumentTree.place(of: item.id, in: items)?.parent == nil)
        let folders = DocumentTree.folders(in: items, excluding: item.id)
        if !folders.isEmpty { Divider() }
        ForEach(folders, id: \.item.id) { folder in
          Button(String(repeating: "   ", count: folder.depth) + (folder.item.title.isEmpty ? "제목 없음" : folder.item.title)) {
            model?.moveDocument(item.id, into: folder.item.id, in: shelf, undoManager: undoManager)
          }
        }
      }
      Divider()
      if item.isFolder {
        Button("폴더 풀기") { model?.ungroupFolder(item.id, in: shelf, undoManager: undoManager) }
      } else {
        Button("휴지통으로 이동") { trash(item) }
      }
    }
  }

  /// Swap with the sibling above / below without dragging (WCAG 2.5.7). Into and out of folders goes through "폴더로 옮기기".
  private func siblingPlace(_ item: TreeItem, by step: Int) -> DocumentTree.Place? {
    guard let place = DocumentTree.place(of: item.id, in: items) else { return nil }
    let count = place.parent.flatMap { DocumentTree.item($0, in: items)?.children?.count } ?? items.count
    let target = place.index + step
    guard (0..<count).contains(target) else { return nil }
    // The index counts the tree before the move, as a drop does.
    return DocumentTree.Place(parent: place.parent, index: step < 0 ? target : target + 1)
  }

  private func moveSibling(_ item: TreeItem, by step: Int) {
    guard let place = siblingPlace(item, by: step) else { return }
    model?.moveDocument(item.id, to: place, in: shelf, undoManager: undoManager)
  }

  private var collapsed: Binding<Set<DocumentID>> {
    Binding(
      get: { Set(collapsedText.split(separator: ",").map { DocumentID(rawValue: String($0)) }) },
      set: { collapsedText = $0.map(\.rawValue).sorted().joined(separator: ",") })
  }

  private var isRenaming: Bool {
    if case .rename = naming { true } else { false }
  }

  private var promptTitle: String {
    switch naming {
    case .new(let kind): newKinds.first { $0.kind == kind }?.title ?? "새 폴더"
    case .rename: "이름 바꾸기"
    case nil: ""
    }
  }

  private var isNaming: Binding<Bool> {
    Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })
  }

  private func beginNew(_ kind: TreeItem.Kind) {
    nameText = ""
    naming = .new(kind)
  }

  private func beginRename(_ item: TreeItem) {
    nameText = item.title
    naming = .rename(item.id)
  }

  /// A new item goes into the selected folder (at its end), or right after the selected document, or at the very end.
  private var newPlace: DocumentTree.Place {
    guard let selection, let item = DocumentTree.item(selection, in: items),
      let place = DocumentTree.place(of: selection, in: items)
    else { return .init(parent: nil, index: items.count) }
    if item.isFolder { return .init(parent: item.id, index: item.children?.count ?? 0) }
    return .init(parent: place.parent, index: place.index + 1)
  }

  private func commitName() {
    guard let model, let naming else { return }
    self.naming = nil
    let title = nameText.trimmingCharacters(in: .whitespacesAndNewlines)
    switch naming {
    case .rename(let id):
      model.renameDocument(id, to: title, in: shelf, undoManager: undoManager)
    case .new(let kind):
      let place = newPlace
      Task {
        do {
          let id = try await model.addDocument(kind, title: title, in: shelf, at: place, undoManager: undoManager)
          if let parent = place.parent { collapsed.wrappedValue.remove(parent) }
          // Made from the `+` of a closed panel: open it so the new item is seen. The panel's @AppStorage follows the default.
          UserDefaults.standard.set(true, forKey: expandedKey)
          selection = id
        } catch {
          toasts.show("만들지 못했어요. \(error.localizedDescription)", systemImage: "exclamationmark.circle")
        }
      }
    }
  }

  private func trash(_ item: TreeItem) {
    guard let model else { return }
    let name = item.title.isEmpty ? "제목 없음" : item.title
    Task {
      do {
        try await model.trashDocument(item.id, in: shelf, undoManager: undoManager)
        let actionName = undoManager?.undoActionName
        toasts.show(
          "\(KoreanParticle.attach(.objectMarker, to: "'\(name)'")) 휴지통으로 옮겼어요", systemImage: "trash",
          action: .init(title: "되돌리기") {
            if undoManager?.undoActionName == actionName { undoManager?.undo() }
          },
          duration: .seconds(5))
      } catch {
        toasts.show("휴지통으로 옮기지 못했어요. 아무것도 바꾸지 않았어요. \(error.localizedDescription)", systemImage: "exclamationmark.circle")
      }
    }
  }
}
