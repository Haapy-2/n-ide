import Foundation
import NovelCore
import SwiftUI
import XCTest
@testable import NovelEditor

/// Materials and plot trees in `ProjectModel`: files are written before listing, trashed (never deleted), and ⌘Z brings them back.
@MainActor
final class DocumentShelfModelTests: XCTestCase {
  private var folder: URL!
  private var trash: URL!
  private var store: ProjectStore!

  override func setUp() async throws {
    let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    folder = repo.appending(path: "build/tmp/\(UUID().uuidString)")
    trash = folder.appending(path: "휴지통")
    try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
    store = try ProjectStore.create(at: folder.appending(path: "작품.novel"), title: "x")
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
  }

  private func makeModel(trashFails: Bool = false) throws -> ProjectModel {
    let trash = trash!
    return ProjectModel(
      project: try store.loadProject(), store: store, queue: SaveQueue(retryDelays: [.milliseconds(5)]),
      moveToTrash: { url in
        if trashFails { throw CocoaError(.fileWriteNoPermission) }
        let destination = trash.appending(path: UUID().uuidString + "-" + url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
      })
  }

  private func makeUndo() -> UndoManager {
    let undo = UndoManager()
    undo.groupsByEvent = false
    return undo
  }

  private func grouped(_ undo: UndoManager, _ work: () async throws -> Void) async rethrows {
    undo.beginUndoGrouping()
    try await work()
    undo.endUndoGrouping()
  }

  private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }

  func testAddWritesFileThenListsAndUndoTrashesIt() async throws {
    let model = try makeModel()
    let undo = makeUndo()
    var id: DocumentID!
    try await grouped(undo) {
      id = try await model.addDocument(.character, title: "한서윤", in: .lore, at: .init(parent: nil, index: 0), undoManager: undo)
    }

    XCTAssertTrue(exists(store.layout.loreFile(id)))
    XCTAssertEqual(try store.loadProject().lore.map(\.title), ["한서윤"])
    XCTAssertEqual(undo.undoActionName, "새 자료")

    undo.undo()
    await model.finishFileUndos()
    XCTAssertEqual(try store.loadProject().lore, [])
    XCTAssertFalse(exists(store.layout.loreFile(id)), "지운 게 아니라 휴지통으로")

    undo.redo()
    await model.finishFileUndos()
    XCTAssertEqual(try store.loadProject().lore.map(\.id), [id])
    XCTAssertTrue(exists(store.layout.loreFile(id)))
  }

  /// A trashed document comes back with ⌘Z to the same folder and position, body intact.
  func testTrashAndUndoRestoreIntoTheSameFolder() async throws {
    let model = try makeModel()
    let folderID = try await model.addDocument(.folder, title: "인물", in: .lore, at: .init(parent: nil, index: 0))
    let first = try await model.addDocument(.character, title: "첫째", in: .lore, at: .init(parent: folderID, index: 0))
    let second = try await model.addDocument(.character, title: "둘째", in: .lore, at: .init(parent: folderID, index: 1))
    try store.writeLore("둘째 설정", id: second)
    let undo = makeUndo()

    try await grouped(undo) { try await model.trashDocument(second, in: .lore, undoManager: undo) }

    XCTAssertFalse(exists(store.layout.loreFile(second)))
    XCTAssertEqual(DocumentTree.item(folderID, in: try store.loadProject().lore)?.children?.map(\.id), [first])

    undo.undo()
    await model.finishFileUndos()
    XCTAssertEqual(DocumentTree.item(folderID, in: try store.loadProject().lore)?.children?.map(\.id), [first, second])
    XCTAssertEqual(try store.readLore(second), "둘째 설정")
  }

  func testTrashFailureChangesNothing() async throws {
    let model = try makeModel(trashFails: true)
    let id = try await model.addDocument(.plot, title: "1부", in: .plots, at: .init(parent: nil, index: 0))

    do {
      try await model.trashDocument(id, in: .plots)
      XCTFail("오류가 나야 한다")
    } catch {}

    XCTAssertEqual(try store.loadProject().plots.map(\.id), [id])
    XCTAssertTrue(exists(store.layout.plotMemoFile(id)))
  }

  /// A document migrated from format 2 has its body only in `notes/`; trashing moves that file and ⌘Z brings it back.
  func testTrashMovesAMigratedNoteBody() async throws {
    let id = DocumentID.make()
    var project = try store.loadProject()
    project.lore = [TreeItem(id: id, title: "옛 메모", kind: .document)]
    try store.saveProject(project)
    try FileManager.default.createDirectory(at: store.layout.notesFolder, withIntermediateDirectories: true)
    try Data("옛 본문".utf8).write(to: store.layout.legacyNoteFile(id))
    let model = try makeModel()
    let undo = makeUndo()

    try await grouped(undo) { try await model.trashDocument(id, in: .lore, undoManager: undo) }
    XCTAssertFalse(exists(store.layout.legacyNoteFile(id)))

    undo.undo()
    await model.finishFileUndos()
    XCTAssertEqual(try store.readLore(id), "옛 본문")
  }

  /// Rename, move into a folder and ungroup are one ⌘Z each, and ungrouping never drops what was inside.
  func testRenameMoveUngroupUndoInOrder() async throws {
    let model = try makeModel()
    let folderID = try await model.addDocument(.folder, title: "인물", in: .lore, at: .init(parent: nil, index: 0))
    let doc = try await model.addDocument(.character, in: .lore, at: .init(parent: nil, index: 1))
    let undo = makeUndo()
    let start = model.documents(.lore)

    await grouped(undo) { model.renameDocument(doc, to: "  한서윤 ", in: .lore, undoManager: undo) }
    await grouped(undo) { model.moveDocument(doc, into: folderID, in: .lore, undoManager: undo) }
    let moved = model.documents(.lore)
    await grouped(undo) { model.ungroupFolder(folderID, in: .lore, undoManager: undo) }

    XCTAssertEqual(model.documents(.lore).map(\.title), ["한서윤"])
    undo.undo()
    XCTAssertEqual(model.documents(.lore), moved)
    undo.undo()
    undo.undo()
    XCTAssertEqual(model.documents(.lore), start)
    await model.finishProjectSaves()
    XCTAssertEqual(try store.loadProject().lore, start)
  }

  /// Sidebar drag (PLAN ch.20 ①-d d4): the drop slot maps to a tree place, the move is saved, and ⌘Z puts the order back.
  func testDragDropMovesIntoAndOutOfFoldersWithUndo() async throws {
    let model = try makeModel()
    let folderID = try await model.addDocument(.folder, title: "인물", in: .lore, at: .init(parent: nil, index: 0))
    let a = try await model.addDocument(.character, title: "한서윤", in: .lore, at: .init(parent: folderID, index: 0))
    let b = try await model.addDocument(.world, title: "도시", in: .lore, at: .init(parent: nil, index: 1))
    let undo = makeUndo()
    let start = model.documents(.lore)
    typealias List = DocumentTreeList<EmptyView, EmptyView>
    func drop(_ id: DocumentID, before destination: Int, collapsed: Set<DocumentID> = []) async {
      let items = model.documents(.lore)
      let rows = List.rows(items, collapsed: collapsed)
      let place = List.dropPlace(before: destination, rows: rows, items: items, collapsed: collapsed)
      await grouped(undo) { model.moveDocument(id, to: place, in: .lore, undoManager: undo) }
    }
    func titles() -> [String] {
      List.rows(model.documents(.lore), collapsed: []).map { String(repeating: " ", count: $0.depth * 2) + $0.item.title }
    }

    // Rows: 인물, 한서윤, 도시. Right under an open folder goes inside it.
    await drop(b, before: 1)
    XCTAssertEqual(titles(), ["인물", "  도시", "  한서윤"])
    // At the very top: out of the folder, first at the top level.
    await drop(a, before: 0)
    XCTAssertEqual(titles(), ["한서윤", "인물", "  도시"])
    // Under a folded folder goes after it, not inside.
    await drop(a, before: 2, collapsed: [folderID])
    XCTAssertEqual(titles(), ["인물", "  도시", "한서윤"])
    // A folder can't go inside itself: dropping it under its own child changes nothing.
    await drop(folderID, before: 2)
    XCTAssertEqual(titles(), ["인물", "  도시", "한서윤"])

    while undo.canUndo { undo.undo() }
    XCTAssertEqual(model.documents(.lore), start)
    await model.finishProjectSaves()
    XCTAssertEqual(try store.loadProject().lore, start)
  }

  /// A new item's name is typed in a row shown where it will go, inside an open folder too; nothing is stored for it.
  func testNewItemNameRowSitsWhereTheItemWillGo() async throws {
    let model = try makeModel()
    let folderID = try await model.addDocument(.folder, title: "인물", in: .lore, at: .init(parent: nil, index: 0))
    _ = try await model.addDocument(.character, title: "한서윤", in: .lore, at: .init(parent: folderID, index: 0))
    typealias List = DocumentTreeList<EmptyView, EmptyView>
    let items = model.documents(.lore)
    func ids(_ naming: DocumentNaming?) -> [DocumentID] {
      List.rows(List.shown(items, naming: naming), collapsed: []).map(\.id)
    }

    XCTAssertEqual(ids(.new(.character, .init(parent: folderID, index: 1)))[2], List.draftID)
    XCTAssertEqual(ids(.new(.folder, .init(parent: nil, index: 0)))[0], List.draftID)
    XCTAssertEqual(ids(.rename(folderID)).count, 2)
    XCTAssertEqual(model.documents(.lore), items)
  }

  /// Files missing from the tree (a list restored from backup) come back at the end; listed and empty ones don't.
  func testAdoptsUnlistedFilesOfBothShelves() async throws {
    let model = try makeModel()
    let listed = try await model.addDocument(.character, title: "있음", in: .lore, at: .init(parent: nil, index: 0))
    try store.writeLore("있음", id: listed)
    let lost = DocumentID.make()
    try store.writeLore("목록 밖 자료", id: lost)
    let lostPlot = DocumentID.make()
    try store.writePlotMemo("목록 밖 플롯", id: lostPlot)

    let adopted = await model.adoptUnlistedDocuments()

    XCTAssertEqual(adopted, 2)
    XCTAssertEqual(try store.loadProject().lore.map(\.title), ["있음", "되찾은 자료"])
    XCTAssertEqual(try store.loadProject().plots.map(\.id), [lostPlot])
    let again = await model.adoptUnlistedDocuments()
    XCTAssertEqual(again, 0)
  }

  /// A picture used only in a trashed materials document stays: ⌘Z can bring that document back (decision 57).
  func testPictureScanCountsTrashedDocuments() async throws {
    let model = try makeModel()
    let name = "11111111-1111-1111-1111-111111111111.png"
    let id = try await model.addDocument(.world, in: .lore, at: .init(parent: nil, index: 0))
    try store.writeLore("지도\n![](../images/\(name))", id: id)
    try await model.trashDocument(id, in: .lore)

    let scan = await model.scanImageUse()

    XCTAssertTrue(scan.unused([name]).isEmpty)
  }

  // MARK: - Editing a document in the design window's own saver (decisions 58·59)

  private func open(_ id: DocumentID, in model: ProjectModel, text: String) -> ManuscriptTextView {
    open(id.bodyID, with: model.documentAutosaver, store: model.store, text: text)
  }

  private func open(_ id: EpisodeID, with saver: EpisodeAutosaver, store: ProjectStore, text: String) -> ManuscriptTextView {
    let textView = ManuscriptTextView.make()
    textView.replaceAllText(with: text)
    saver.attach(textView)
    saver.begin(episode: id, version: try? store.readEpisodeVersion(id))
    return textView
  }

  private func type(_ text: String, into textView: ManuscriptTextView, _ model: ProjectModel) {
    type(text, into: textView, saver: model.documentAutosaver)
  }

  private func type(_ text: String, into textView: ManuscriptTextView, saver: EpisodeAutosaver) {
    textView.insertText(text, replacementRange: NSRange(location: textView.string.utf16.count, length: 0))
    saver.textDidChange()
  }

  /// The writing window's episode and the design window's document are open at once; each saves to its own file.
  func testEpisodeAndDocumentEditOpenSideBySide() async throws {
    let model = try makeModel()
    let episode = try await model.addEpisode()
    let document = try await model.addDocument(.character, title: "한서윤", in: .lore, at: .init(parent: nil, index: 0))
    let episodeView = open(episode, with: model.autosaver, store: store, text: try store.readEpisode(episode))
    let documentView = open(document, in: model, text: "")

    type("원고 VERIFY1", into: episodeView, saver: model.autosaver)
    type("자료 VERIFY2", into: documentView, model)
    type(" 더", into: episodeView, saver: model.autosaver)
    await model.autosaver.flush()
    await model.documentAutosaver.flush()

    XCTAssertTrue(try store.readEpisode(episode).hasSuffix("원고 VERIFY1 더"))
    XCTAssertEqual(try store.readLore(document), "자료 VERIFY2")
  }

  /// Closing the design window (alone, or with the writing window) finishes the document's last words (W2).
  func testClosingDesignWindowSavesTheDocument() async throws {
    let model = try makeModel()
    let id = try await model.addDocument(.plot, title: "1부", in: .plots, at: .init(parent: nil, index: 0))
    let textView = open(id, in: model, text: "")
    type("닫기 직전 VERIFY", into: textView, model)

    model.documentAutosaver.startFinishing()
    await WorkspaceView.finishClosing(model, saver: model.documentAutosaver) { false }

    XCTAssertEqual(try String(contentsOf: store.layout.plotMemoFile(id), encoding: .utf8), "닫기 직전 VERIFY")
    XCTAssertFalse(model.documentAutosaver.hasUnsavedChanges)
  }

  /// A picture put into a document that isn't saved yet still counts as used, so cleanup won't trash it.
  func testPictureScanCountsUnsavedDocumentText() async throws {
    let model = try makeModel()
    let name = "22222222-2222-2222-2222-222222222222.png"
    let id = try await model.addDocument(.world, in: .lore, at: .init(parent: nil, index: 0))
    let textView = open(id, in: model, text: "")
    type("![](../images/\(name))", into: textView, model)

    let scan = await model.scanImageUse()

    XCTAssertTrue(scan.unused([name]).isEmpty)
  }

  /// Typing in an open materials document saves to `lore/`, never to `episodes/`, and a manual snapshot keeps it.
  func testEditingADocumentSavesToItsOwnFileAndSnapshots() async throws {
    let model = try makeModel()
    let id = try await model.addDocument(.character, title: "한서윤", in: .lore, at: .init(parent: nil, index: 0))
    let textView = open(id, in: model, text: "")
    type("이름: 한서윤 VERIFY", into: textView, model)

    await model.documentAutosaver.flush()
    let snapshot = try await model.documentAutosaver.takeManualSnapshot()

    XCTAssertEqual(try store.readLore(id), "이름: 한서윤 VERIFY")
    XCTAssertFalse(exists(store.layout.episodeFile(id.bodyID)))
    XCTAssertEqual(try store.snapshots(of: id.bodyID).map(\.id), snapshot.map { [$0.id] })
    XCTAssertEqual(try snapshot.map { try store.readSnapshot($0) }, "이름: 한서윤 VERIFY")
    XCTAssertEqual(model.bodyTitle(id.bodyID), "한서윤")
  }

  /// Trashing the open document saves the last words first (they're in the Trash copy) and no later save recreates the file.
  func testTrashingTheOpenDocumentSavesFirstAndDoesNotResurrect() async throws {
    let model = try makeModel()
    let id = try await model.addDocument(.plot, title: "1부", in: .plots, at: .init(parent: nil, index: 0))
    let textView = open(id, in: model, text: "")
    type("마지막 장면", into: textView, model)

    try await model.trashDocument(id, in: .plots)
    type(" 지운 뒤 입력", into: textView, model)
    try await Task.sleep(for: .milliseconds(200))
    await model.documentAutosaver.flush()

    XCTAssertFalse(exists(store.layout.plotMemoFile(id)), "휴지통으로 보낸 플롯 메모가 다시 생기면 안 된다")
    let trashed = try FileManager.default.contentsOfDirectory(at: trash, includingPropertiesForKeys: nil)
    XCTAssertEqual(try trashed.map { try String(contentsOf: $0, encoding: .utf8) }, ["마지막 장면"])
    XCTAssertFalse(model.documentAutosaver.hasUnsavedChanges)
  }

  /// A format 2 note opens from `notes/`, its first save lands in `lore/`, and the old file stays.
  func testEditingAMigratedNoteSavesIntoLore() async throws {
    let id = DocumentID.make()
    var project = try store.loadProject()
    project.lore = [TreeItem(id: id, title: "옛 메모", kind: .document)]
    try store.saveProject(project)
    try FileManager.default.removeItem(at: store.layout.loreFolder)
    try FileManager.default.createDirectory(at: store.layout.notesFolder, withIntermediateDirectories: true)
    try Data("옛 본문".utf8).write(to: store.layout.legacyNoteFile(id))
    let model = try makeModel()

    let textView = open(id, in: model, text: try store.readEpisode(id.bodyID))
    type(" 더함", into: textView, model)
    await model.documentAutosaver.flush()

    XCTAssertEqual(try store.readLore(id), "옛 본문 더함")
    XCTAssertEqual(try String(contentsOf: store.layout.legacyNoteFile(id), encoding: .utf8), "옛 본문")
  }
}
