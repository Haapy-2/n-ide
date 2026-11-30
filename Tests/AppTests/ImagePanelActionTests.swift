import Foundation
import NovelCore
import XCTest
@testable import NovelEditor

/// Picture panel right-click actions (PLAN ch.19 #8, decisions 52·55): rename and Trash with ⌘Z, swapping a picture in every
/// episode with a snapshot first, and the `쓰인 곳` labels.
@MainActor
final class ImagePanelActionTests: XCTestCase {
  private var folder: URL!
  private var trash: URL!
  private var store: ProjectStore!

  override func setUp() async throws {
    let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    folder = repo.appending(path: "build/tmp/image-panel-\(UUID().uuidString)")
    trash = folder.appending(path: "휴지통")
    try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
    store = try ProjectStore.create(at: folder.appending(path: "작품.novel"), title: "x")
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
  }

  private func makeModel() throws -> ProjectModel {
    let trash = trash!
    return ProjectModel(
      project: try store.loadProject(), store: store, queue: SaveQueue(retryDelays: [.milliseconds(5)]),
      autosaveDelay: .milliseconds(20),
      moveToTrash: { url in
        let destination = trash.appending(path: url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
      })
  }

  private func waitUntil(_ condition: () throws -> Bool, timeout: Duration = .seconds(3)) async {
    let end = ContinuousClock.now + timeout
    while (try? condition()) != true, ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(10)) }
  }

  private func exists(_ name: String) -> Bool {
    FileManager.default.fileExists(atPath: store.layout.imageFile(named: name).path(percentEncoded: false))
  }

  // MARK: - Rename

  func testRenameChangesOnlyProjectJSONAndUndoRestoresIt() async throws {
    let model = try makeModel()
    let file = try store.addImage(Data([1]), fileExtension: "png")
    let id = ImageID(fileName: file)
    model.addImageNames([ImageMeta(id: id, name: "지도")])
    let undo = UndoManager()
    undo.groupsByEvent = false

    undo.beginUndoGrouping()
    model.renameImage(id, to: "  옛 지도 ", undoManager: undo)
    undo.endUndoGrouping()
    XCTAssertEqual(model.project.images.first?.name, "옛 지도")
    await waitUntil { try self.store.loadProject().images.first?.name == "옛 지도" }
    XCTAssertEqual(try store.loadProject().images.first?.name, "옛 지도")
    XCTAssertEqual(undo.undoActionName, "그림 이름 변경")

    undo.undo()
    XCTAssertEqual(model.project.images.first?.name, "지도")
    undo.redo()
    XCTAssertEqual(model.project.images.first?.name, "옛 지도")

    model.renameImage(id, to: "   ", undoManager: undo)
    XCTAssertEqual(model.project.images.first?.name, "옛 지도", "an empty name is ignored")
  }

  func testNamingARecoveredPictureAddsItAndUndoRemovesIt() throws {
    let model = try makeModel()
    let id = ImageID(fileName: try store.addImage(Data([1]), fileExtension: "png"))
    let undo = UndoManager()
    undo.groupsByEvent = false
    undo.beginUndoGrouping()
    model.renameImage(id, to: "표지", undoManager: undo)
    undo.endUndoGrouping()
    XCTAssertEqual(model.project.images, [ImageMeta(id: id, name: "표지")])
    undo.undo()
    XCTAssertTrue(model.project.images.isEmpty)
  }

  // MARK: - Trash

  func testTrashMovesTheFileAndUndoBringsItBack() async throws {
    let model = try makeModel()
    let file = try store.addImage(Data([1, 2]), fileExtension: "png")
    let undo = UndoManager()
    undo.groupsByEvent = false

    undo.beginUndoGrouping()
    try await model.trashImage(fileName: file, undoManager: undo)
    undo.endUndoGrouping()
    XCTAssertFalse(exists(file))
    XCTAssertTrue(FileManager.default.fileExists(atPath: trash.appending(path: file).path(percentEncoded: false)))

    undo.undo()
    await model.finishFileUndos()
    XCTAssertTrue(exists(file), "⌘Z takes it out of the Trash")
    undo.redo()
    await model.finishFileUndos()
    XCTAssertFalse(exists(file))
  }

  /// The body has its own undo, so a picture brought back and then used must not go to the Trash again on the panel's ⇧⌘Z.
  func testRedoingTheTrashLeavesAPictureThatIsNowUsed() async throws {
    let model = try makeModel()
    let file = try store.addImage(Data([1, 2]), fileExtension: "png")
    let episode = try await model.addEpisode()
    let undo = UndoManager()
    undo.groupsByEvent = false

    undo.beginUndoGrouping()
    try await model.trashImage(fileName: file, undoManager: undo)
    undo.endUndoGrouping()
    undo.undo()
    await model.finishFileUndos()
    try store.writeEpisode("가\n![](../images/\(file))", id: episode)

    undo.redo()
    await model.finishFileUndos()
    XCTAssertTrue(exists(file), "a used picture stays in images/")
    XCTAssertNotNil(model.errorMessage)
  }

  /// Decision 57: a picture only an old snapshot points at stays, so restoring that snapshot never shows a broken box.
  func testTrashKeepsAPictureOnlyASnapshotUses() async throws {
    let model = try makeModel()
    let file = try store.addImage(Data([1, 2]), fileExtension: "png")
    let episode = try await model.addEpisode()
    try store.writeSnapshot("옛 글\n![](../images/\(file))", episode: episode, kind: .auto)

    do {
      try await model.trashImage(fileName: file, undoManager: nil)
      XCTFail("a snapshot-only picture must not move")
    } catch let error as ImageInUse {
      XCTAssertEqual(error.place, .snapshot)
    }
    XCTAssertTrue(exists(file))
  }

  /// An episode in the Trash comes back with ⌘Z, so a picture only its body uses must stay (no snapshot holds that line).
  func testTrashKeepsAPictureOnlyATrashedEpisodeUses() async throws {
    let model = try makeModel()
    let file = try store.addImage(Data([1, 2]), fileExtension: "png")
    let episode = try await model.addEpisode()
    try store.writeEpisode("가\n![](../images/\(file))", id: episode)
    try await model.trashEpisode(episode, undoManager: UndoManager())

    let result = await model.trashImages([file], actionName: "안 쓰는 그림 정리", undoManager: nil)
    XCTAssertEqual(result.moved, 0)
    XCTAssertEqual(result.kept, [.trashedEpisode])
    XCTAssertTrue(exists(file))
  }

  /// The cleanup menu moves several pictures as one ⌘Z step, skipping one used meanwhile.
  func testCleanupMovesAllUnusedAsOneUndoStep() async throws {
    let model = try makeModel()
    let one = try store.addImage(Data([1]), fileExtension: "png")
    let two = try store.addImage(Data([2]), fileExtension: "jpg")
    let used = try store.addImage(Data([3]), fileExtension: "png")
    let episode = try await model.addEpisode()
    try store.writeEpisode("가\n![](../images/\(used))", id: episode)
    let undo = UndoManager()
    undo.groupsByEvent = false

    undo.beginUndoGrouping()
    let result = await model.trashImages([one, two, used], actionName: "안 쓰는 그림 정리", undoManager: undo)
    undo.endUndoGrouping()
    XCTAssertEqual(result.moved, 2)
    XCTAssertEqual(result.kept, [.manuscript])
    XCTAssertFalse(exists(one))
    XCTAssertFalse(exists(two))
    XCTAssertTrue(exists(used))
    XCTAssertEqual(undo.undoActionName, "안 쓰는 그림 정리")

    undo.undo()
    await model.finishFileUndos()
    XCTAssertTrue(exists(one) && exists(two), "one ⌘Z brings both back")
    XCTAssertFalse(undo.canUndo)
    undo.redo()
    await model.finishFileUndos()
    XCTAssertFalse(exists(one) || exists(two))
  }

  func testCleanupMovesNothingWhenABodyCannotBeRead() async throws {
    let model = try makeModel()
    let file = try store.addImage(Data([1]), fileExtension: "png")
    let episode = try await model.addEpisode()
    let body = store.layout.episodeFile(episode)
    try FileManager.default.removeItem(at: body)
    try FileManager.default.createDirectory(at: body, withIntermediateDirectories: true)

    let result = await model.trashImages([file], actionName: "안 쓰는 그림 정리", undoManager: nil)
    XCTAssertEqual(result.moved, 0)
    XCTAssertGreaterThan(result.unreadable, 0)
    XCTAssertTrue(exists(file))
  }

  // MARK: - Swap (decision 55)

  func testSwapRewritesOnlyThatPictureInEveryEpisodeWithASnapshotFirst() async throws {
    let model = try makeModel()
    let old = try store.addImage(Data([1]), fileExtension: "png")
    let other = try store.addImage(Data([2]), fileExtension: "png")
    let new = try store.addImage(Data([3]), fileExtension: "png")
    let first = try await model.addEpisode()
    let second = try await model.addEpisode()
    let untouched = try await model.addEpisode()
    try store.writeEpisode("가\n![](../images/\(old))\n나\n  ![](images/\(old))", id: first)
    try store.writeEpisode("![](../images/\(other))\n![](../images/\(old))", id: second)
    try store.writeEpisode("![](../images/\(other))", id: untouched)

    let report = await ImageSwap.run(
      from: old, to: new, in: [first, second, untouched], memo: "그림 '지도' 바꾸기", model: model)

    XCTAssertEqual(report.episodes, [first, second])
    XCTAssertEqual(report.count, 3)
    XCTAssertEqual(report.skipped, 0)
    XCTAssertEqual(try store.readEpisode(first), "가\n![](../images/\(new))\n나\n![](../images/\(new))")
    XCTAssertEqual(try store.readEpisode(second), "![](../images/\(other))\n![](../images/\(new))")
    XCTAssertEqual(try store.readEpisode(untouched), "![](../images/\(other))")
    XCTAssertTrue(exists(old), "the old file stays")
    let memos = try store.snapshots(of: first).compactMap { store.readMemo($0) }
    XCTAssertTrue(memos.contains { $0.hasPrefix("그림 '지도' 바꾸기 · 바꾸기 전") }, "\(memos)")

    let back = await ImageSwap.run(from: new, to: old, in: [], only: report.changed, memo: "되돌림", model: model)
    XCTAssertEqual(back.count, 3)
    XCTAssertEqual(try store.readEpisode(second), "![](../images/\(other))\n![](../images/\(old))")
  }

  /// A line written by hand with other letter case (`.PNG`) shows the same file on disk and is counted as its use,
  /// so swapping that picture must change it too instead of leaving the old picture in the episode.
  func testSwapAlsoRewritesALineThatDiffersOnlyInCase() async throws {
    let model = try makeModel()
    let old = try store.addImage(Data([1]), fileExtension: "png")
    let new = try store.addImage(Data([2]), fileExtension: "png")
    let episode = try await model.addEpisode()
    let shouted = old.dropLast(3) + "PNG"
    try store.writeEpisode("![](../images/\(shouted))\n가", id: episode)

    let report = await ImageSwap.run(from: old, to: new, in: [episode], memo: "바꾸기", model: model)

    XCTAssertEqual(report.count, 1)
    XCTAssertEqual(try store.readEpisode(episode), "![](../images/\(new))\n가")
    let back = await ImageSwap.run(from: new, to: old, in: [], only: report.changed, memo: "되돌림", model: model)
    XCTAssertEqual(back.count, 1)
    XCTAssertEqual(try store.readEpisode(episode), "![](../images/\(old))\n가")
  }

  /// A line pointing at the new picture that the swap didn't make (there before, or added since) stays when the swap is undone.
  func testUndoingASwapTurnsBackOnlyTheLinesItChanged() async throws {
    let model = try makeModel()
    let old = try store.addImage(Data([1]), fileExtension: "png")
    let new = try store.addImage(Data([2]), fileExtension: "png")
    let episode = try await model.addEpisode()
    try store.writeEpisode("![](../images/\(new))\n가\n![](../images/\(old))", id: episode)

    let report = await ImageSwap.run(from: old, to: new, in: [episode], memo: "바꾸기", model: model)
    XCTAssertEqual(report.count, 1)
    XCTAssertEqual(report.changed, [episode: [1]])
    // The writer drags the new picture in once more before undoing.
    try store.writeEpisode("![](../images/\(new))\n가\n![](../images/\(new))\n![](../images/\(new))", id: episode)

    let back = await ImageSwap.run(from: new, to: old, in: [], only: report.changed, memo: "되돌림", model: model)
    XCTAssertEqual(back.count, 1)
    XCTAssertEqual(
      try store.readEpisode(episode), "![](../images/\(new))\n가\n![](../images/\(old))\n![](../images/\(new))")
    let again = await ImageSwap.run(from: old, to: new, in: [], only: report.changed, memo: "다시", model: model)
    XCTAssertEqual(again.count, 1, "redo changes the same line again")
    XCTAssertEqual(
      try store.readEpisode(episode), "![](../images/\(new))\n가\n![](../images/\(new))\n![](../images/\(new))")
  }

  // MARK: - Used-in labels

  /// The swap's candidate episodes come from here, so an episode whose line differs only in case must be listed too.
  func testUsesOfAPictureIncludeLinesThatDifferOnlyInCase() async throws {
    let file = try store.addImage(Data([1]), fileExtension: "png")
    let one = EpisodeID.make()
    let two = EpisodeID.make()
    let index = ImageUsageIndex(store: store)
    index.activate(
      episodes: [one, two], names: [],
      texts: [one: "![](../images/\(file))", two: "가\n![](../images/\(file.dropLast(3))PNG)"])
    await waitUntil { !index.rows.isEmpty }

    XCTAssertEqual(index.uses(of: file).map(\.number), [1, 2])
  }

  func testUseLabelsNameTheOrdinalOnlyWhenAnEpisodeUsesItTwice() {
    let one = EpisodeID.make()
    let two = EpisodeID.make()
    let occurrence = ImageUsage.Occurrence(fileName: "a.png", range: NSRange(location: 0, length: 1), line: "")
    let uses = [
      ImageUsageIndex.Use(episodeID: one, number: 2, ordinal: 1, occurrence: occurrence),
      ImageUsageIndex.Use(episodeID: two, number: 5, ordinal: 1, occurrence: occurrence),
      ImageUsageIndex.Use(episodeID: two, number: 5, ordinal: 2, occurrence: occurrence),
    ]
    XCTAssertEqual(uses.map { ImagePanelHost.label($0, in: uses) }, ["2화", "5화 (1번째)", "5화 (2번째)"])
  }
}
