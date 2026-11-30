import Foundation
import NovelCore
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
}
