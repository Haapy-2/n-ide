import Foundation
import NovelCore
import XCTest
@testable import NovelEditor

@MainActor
final class ProjectModelTests: XCTestCase {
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

  /// A model that moves to a "trash" inside the test folder instead of the real Trash.
  /// `trashDelay`: time taken to move to the trash (to reproduce mid-move states).
  private func makeModel(trashFails: Bool = false, trashDelay: TimeInterval = 0) throws -> ProjectModel {
    let trash = trash!
    return ProjectModel(
      project: try store.loadProject(), store: store, queue: SaveQueue(retryDelays: [.milliseconds(5)]),
      autosaveDelay: .milliseconds(20),
      moveToTrash: { url in
        if trashFails { throw CocoaError(.fileWriteNoPermission) }
        if trashDelay > 0 { Thread.sleep(forTimeInterval: trashDelay) }
        let destination = trash.appending(path: url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
      })
  }

  /// Episode files missing from `project.json`, like a list restored from backup, come in at the end as "recovered episodes" and are saved to the list.
  /// Empty files (traces of quitting mid-creation) aren't added.
  func testAdoptsEpisodeFilesMissingFromList() async throws {
    let model = try makeModel()
    let kept = try await model.addEpisode()
    let lost = EpisodeID.make()
    try store.writeEpisode("백업 뒤에 쓴 회차", id: lost)
    try store.writeEpisode("", id: EpisodeID.make())

    let adopted = await model.adoptUnlistedEpisodes()

    XCTAssertEqual(adopted, 1)
    XCTAssertEqual(model.episodes.map(\.id), [kept, lost])
    XCTAssertEqual(model.episodes.last?.title, "되찾은 회차")
    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [kept, lost])
    let again = await model.adoptUnlistedEpisodes()
    XCTAssertEqual(again, 0, "두 번 불러도 한 번만 넣는다")
  }

  func testAddEpisodeCreatesEmptyFileAndSavesList() async throws {
    let model = try makeModel()

    let first = try await model.addEpisode()
    let second = try await model.addEpisode()
    let middle = try await model.addEpisode(after: first)

    XCTAssertEqual(model.episodes.map(\.id), [first, middle, second])
    XCTAssertEqual(try store.readEpisode(middle), "")
    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [first, middle, second])
    XCTAssertEqual(model.episodes[0].goal, 5_000)
  }

  func testRenameTrimsAndSaves() async throws {
    let model = try makeModel()
    let id = try await model.addEpisode()

    await model.renameEpisodes([id: "  첫 만남 \n"], reason: .single)

    XCTAssertEqual(model.episode(id)?.title, "첫 만남")
    XCTAssertEqual(try store.loadProject().episodes.first?.title, "첫 만남")
  }

  func testMoveChangesOrderButNotFileNames() async throws {
    let model = try makeModel()
    let a = try await model.addEpisode()
    let b = try await model.addEpisode()
    let c = try await model.addEpisode()

    await model.moveEpisodes(rows: IndexSet(integer: 2), before: 0)

    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [c, a, b])
    let files = try FileManager.default.contentsOfDirectory(atPath: store.layout.episodesFolder.path(percentEncoded: false))
    XCTAssertEqual(Set(files), Set([a, b, c].map { "\($0.rawValue).md" }))
  }

  func testTrashMovesFileAndRemovesFromList() async throws {
    let model = try makeModel()
    let keep = try await model.addEpisode()
    let gone = try await model.addEpisode()
    try store.writeEpisode("지울 회차 본문", id: gone)

    try await model.trashEpisode(gone)

    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [keep])
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.layout.episodeFile(gone).path(percentEncoded: false)))
    let trashed = trash.appending(path: "\(gone.rawValue).md")
    XCTAssertEqual(try String(contentsOf: trashed, encoding: .utf8), "지울 회차 본문", "휴지통에서 되살릴 수 있어야 한다")
  }

  /// If it can't be moved to the trash, deletion stops. File and list stay unchanged; no permanent delete as a substitute.
  func testTrashFailureChangesNothing() async throws {
    let model = try makeModel(trashFails: true)
    let id = try await model.addEpisode()
    try store.writeEpisode("지키는 본문", id: id)

    do {
      try await model.trashEpisode(id)
      XCTFail("오류가 나야 한다")
    } catch {}

    XCTAssertEqual(model.episodes.map(\.id), [id])
    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [id])
    XCTAssertEqual(try store.readEpisode(id), "지키는 본문")
  }

  /// Deleting the episode being edited saves its latest content before trashing, and the file doesn't come back after deletion.
  func testTrashingEditedEpisodeSavesFirstAndDoesNotResurrect() async throws {
    let model = try makeModel()
    let id = try await model.addEpisode()
    let textView = ManuscriptTextView.make()
    textView.replaceAllText(with: "고치던 중")
    model.autosaver.attach(textView)
    model.autosaver.begin(episode: id)
    textView.insertText(" 마지막 문장", replacementRange: NSRange(location: textView.string.utf16.count, length: 0))
    model.autosaver.textDidChange()

    try await model.trashEpisode(id)
    try await Task.sleep(for: .milliseconds(100))  // Let the autosave delay (20ms) pass

    let trashed = trash.appending(path: "\(id.rawValue).md")
    XCTAssertEqual(try String(contentsOf: trashed, encoding: .utf8), "고치던 중 마지막 문장")
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.layout.episodeFile(id).path(percentEncoded: false)))
    XCTAssertFalse(model.autosaver.hasUnsavedChanges)
  }

  /// Typing while the file is on its way to the trash (slow disk, iCloud) must not write a new body file at the old spot.
  /// A save that finds the file missing writes it fresh, so the next open would adopt it as a "recovered episode".
  func testTypingDuringSlowTrashMoveDoesNotRecreateFile() async throws {
    let trash = trash!
    let model = ProjectModel(
      project: try store.loadProject(), store: store, queue: SaveQueue(retryDelays: [.milliseconds(5)]),
      autosaveDelay: .milliseconds(20),
      moveToTrash: { url in
        let destination = trash.appending(path: url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: destination)
        Thread.sleep(forTimeInterval: 0.3)
        return destination
      })
    let id = try await model.addEpisode()
    let textView = ManuscriptTextView.make()
    textView.replaceAllText(with: "지울 회차")
    model.autosaver.attach(textView)
    model.autosaver.begin(episode: id)
    model.autosaver.textDidChange()

    let trashing = Task { try await model.trashEpisode(id) }
    try await Task.sleep(for: .milliseconds(100))
    textView.insertText(" 옮기는 중에 친 글", replacementRange: NSRange(location: textView.string.utf16.count, length: 0))
    model.autosaver.textDidChange()
    try await Task.sleep(for: .milliseconds(100))  // The autosave delay (20ms) passes while the move is still running
    try await trashing.value
    try await Task.sleep(for: .milliseconds(100))

    XCTAssertFalse(
      FileManager.default.fileExists(atPath: store.layout.episodeFile(id).path(percentEncoded: false)),
      "휴지통으로 옮기는 중에 저장이 옛 자리에 회차 파일을 다시 만들면 안 된다")
    XCTAssertEqual(try String(contentsOf: trash.appending(path: "\(id.rawValue).md"), encoding: .utf8), "지울 회차")
    XCTAssertEqual(try store.unlistedEpisodes(excluding: []), [], "다음에 열 때 '되찾은 회차'가 생기면 안 된다")
  }

  /// If that slow move then fails, the episode stays and what was typed during the attempt is saved.
  func testTypingDuringFailedTrashMoveIsSaved() async throws {
    let model = ProjectModel(
      project: try store.loadProject(), store: store, queue: SaveQueue(retryDelays: [.milliseconds(5)]),
      autosaveDelay: .milliseconds(20),
      moveToTrash: { _ in
        Thread.sleep(forTimeInterval: 0.3)
        throw CocoaError(.fileWriteNoPermission)
      })
    let id = try await model.addEpisode()
    let textView = ManuscriptTextView.make()
    textView.replaceAllText(with: "남을 회차")
    model.autosaver.attach(textView)
    model.autosaver.begin(episode: id)
    model.autosaver.textDidChange()

    let trashing = Task { try await model.trashEpisode(id) }
    try await Task.sleep(for: .milliseconds(100))
    textView.insertText(" 옮기는 중에 친 글", replacementRange: NSRange(location: textView.string.utf16.count, length: 0))
    model.autosaver.textDidChange()
    do {
      try await trashing.value
      XCTFail("오류가 나야 한다")
    } catch {}
    try await Task.sleep(for: .milliseconds(100))

    XCTAssertEqual(model.episodes.map(\.id), [id])
    XCTAssertEqual(try store.readEpisode(id), "남을 회차 옮기는 중에 친 글")
    XCTAssertFalse(model.autosaver.hasUnsavedChanges)
  }

  /// An episode whose latest manuscript couldn't be saved isn't trashed. Otherwise only the old body would be in the trash and the latest manuscript lost.
  func testTrashRefusesEpisodeWhoseLastTextIsUnsaved() async throws {
    let model = try makeModel()
    let first = try await model.addEpisode()
    let second = try await model.addEpisode()
    let textView = ManuscriptTextView.make()
    model.autosaver.attach(textView)
    model.autosaver.begin(episode: first)
    // Put a folder where the first episode's file goes so only this episode's save fails.
    let file = store.layout.episodeFile(first)
    try FileManager.default.removeItem(at: file)
    try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
    try Data().write(to: file.appending(path: "막음"))
    textView.insertText("지킬 문장", replacementRange: NSRange(location: 0, length: 0))
    model.autosaver.textDidChange()
    await model.autosaver.flush()
    model.autosaver.leaveEpisode()
    await model.autosaver.flush()
    textView.replaceAllText(with: "")
    model.autosaver.begin(episode: second)

    do {
      try await model.trashEpisode(first)
      XCTFail("저장하지 못한 원고가 있으면 휴지통으로 보내지 않아야 한다")
    } catch {}

    XCTAssertTrue(model.episodes.contains { $0.id == first })
    XCTAssertEqual(model.autosaver.pendingText(for: first), "지킬 문장")
  }

  /// ⌘Z restores the order changed by drag, ⇧⌘Z redoes it. The saved list follows.
  func testUndoAndRedoReorder() async throws {
    let model = try makeModel()
    let a = try await model.addEpisode()
    let b = try await model.addEpisode()
    let c = try await model.addEpisode()
    let undo = UndoManager()
    undo.groupsByEvent = false

    undo.beginUndoGrouping()
    await model.moveEpisodes(rows: IndexSet(integer: 2), before: 0, undoManager: undo)
    undo.endUndoGrouping()
    XCTAssertEqual(model.episodes.map(\.id), [c, a, b])
    XCTAssertEqual(undo.undoActionName, "순서 변경")

    undo.undo()
    await model.finishProjectSaves()
    XCTAssertEqual(model.episodes.map(\.id), [a, b, c])
    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [a, b, c])

    undo.redo()
    await model.finishProjectSaves()
    XCTAssertEqual(model.episodes.map(\.id), [c, a, b])
    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [c, a, b])
  }

  func testUndoRename() async throws {
    let model = try makeModel()
    let id = try await model.addEpisode()
    let undo = UndoManager()
    undo.groupsByEvent = false

    undo.beginUndoGrouping()
    await model.renameEpisodes([id: "새 제목"], reason: .single, undoManager: undo)
    undo.endUndoGrouping()
    undo.undo()
    await model.finishProjectSaves()

    XCTAssertEqual(model.episode(id)?.title, "")
    XCTAssertEqual(try store.loadProject().episodes.first?.title, "")
  }

  private func grouped(_ undo: UndoManager, _ work: () async throws -> Void) async rethrows {
    undo.beginUndoGrouping()
    try await work()
    undo.endUndoGrouping()
  }

  /// A new episode made by mistake is removed with ⌘Z (trash) and brought back with ⇧⌘Z.
  func testUndoAddEpisode() async throws {
    let model = try makeModel()
    let first = try await model.addEpisode()
    let undo = UndoManager()
    undo.groupsByEvent = false
    var added: EpisodeID!
    try await grouped(undo) { added = try await model.addEpisode(after: first, undoManager: undo) }
    XCTAssertEqual(undo.undoActionName, "새 회차")

    undo.undo()
    await model.finishFileUndos()
    XCTAssertEqual(model.episodes.map(\.id), [first])
    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [first])
    XCTAssertTrue(FileManager.default.fileExists(atPath: trash.appending(path: "\(added.rawValue).md").path(percentEncoded: false)))

    undo.redo()
    await model.finishFileUndos()
    XCTAssertEqual(model.episodes.map(\.id), [first, added])
    XCTAssertEqual(try store.readEpisode(added), "")
  }

  /// A trashed episode is taken out with ⌘Z with its original position and body intact, and ⇧⌘Z trashes it again.
  func testUndoTrashRestoresFileAndPosition() async throws {
    let model = try makeModel()
    let a = try await model.addEpisode()
    let b = try await model.addEpisode()
    let c = try await model.addEpisode()
    try store.writeEpisode("되살릴 본문", id: b)
    let undo = UndoManager()
    undo.groupsByEvent = false

    try await grouped(undo) { try await model.trashEpisode(b, undoManager: undo) }
    XCTAssertEqual(model.episodes.map(\.id), [a, c])

    undo.undo()
    await model.finishFileUndos()
    XCTAssertEqual(model.episodes.map(\.id), [a, b, c])
    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [a, b, c])
    XCTAssertEqual(try store.readEpisode(b), "되살릴 본문")

    undo.redo()
    await model.finishFileUndos()
    XCTAssertEqual(model.episodes.map(\.id), [a, c])
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.layout.episodeFile(b).path(percentEncoded: false)))
  }

  /// An episode written in, trashed while open and brought back with ⌘Z keeps saving to its file: a line written
  /// after the undo is on disk for the next launch.
  func testWritingInAnEpisodeBroughtBackFromTrashSurvivesReopen() async throws {
    let model = try makeModel()
    let id = try await model.addEpisode()
    let textView = ManuscriptTextView.make()
    model.autosaver.attach(textView)
    model.autosaver.begin(episode: id)
    textView.insertText("첫 줄", replacementRange: NSRange(location: 0, length: 0))
    model.autosaver.textDidChange()
    await model.autosaver.flush()
    let undo = UndoManager()
    undo.groupsByEvent = false

    try await grouped(undo) { try await model.trashEpisode(id, undoManager: undo) }
    undo.undo()
    await model.finishFileUndos()
    XCTAssertEqual(try store.readEpisode(id), "첫 줄")

    textView.replaceAllText(with: try store.readEpisode(id))
    model.autosaver.begin(episode: id)
    textView.insertText("\n되살린 뒤 쓴 줄", replacementRange: NSRange(location: textView.string.utf16.count, length: 0))
    model.autosaver.textDidChange()
    await model.autosaver.flush()
    model.autosaver.leaveEpisode()
    await model.autosaver.finishProjectWork()

    let reopened = ProjectStore(root: store.layout.root)
    XCTAssertEqual(try reopened.loadProject().episodes.map(\.id), [id])
    XCTAssertEqual(try reopened.readEpisode(id), "첫 줄\n되살린 뒤 쓴 줄")
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: trash.appending(path: "\(id.rawValue).md").path(percentEncoded: false)),
      "휴지통에 같은 회차가 남지 않는다")
  }

  /// Pressing ⌘Z and ⇧⌘Z back to back doesn't desync files and list. Two file moves running separately would interleave.
  func testRapidUndoRedoOfTrashKeepsFileAndListInStep() async throws {
    let model = try makeModel()
    let a = try await model.addEpisode()
    let b = try await model.addEpisode()
    try store.writeEpisode("본문", id: b)
    let undo = UndoManager()
    undo.groupsByEvent = false
    try await grouped(undo) { try await model.trashEpisode(b, undoManager: undo) }

    undo.undo()
    undo.redo()
    await model.finishFileUndos()

    XCTAssertEqual(model.episodes.map(\.id), [a], "다시 실행까지 끝나면 목록에 없다")
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.layout.episodeFile(b).path(percentEncoded: false)))
    undo.undo()
    await model.finishFileUndos()
    XCTAssertEqual(model.episodes.map(\.id), [a, b], "한 번 더 되돌리면 다시 꺼내진다")
    XCTAssertEqual(try store.readEpisode(b), "본문")
  }

  /// If saving the episode list (project.json) fails, it stays as pending work; quit retries and asks if it still fails.
  func testFailedProjectSaveIsRetriedBeforeQuit() async throws {
    let model = try makeModel()
    let id = try await model.addEpisode()
    let projectFile = store.layout.projectFile
    let saved = try Data(contentsOf: projectFile)
    try FileManager.default.removeItem(at: projectFile)
    try FileManager.default.createDirectory(at: projectFile, withIntermediateDirectories: false)
    try Data().write(to: projectFile.appending(path: "막음"))

    await model.renameEpisodes([id: "바꾼 제목"], reason: .single)

    XCTAssertNotNil(model.errorMessage)
    XCTAssertTrue(model.autosaver.hasProjectWork(), "실패한 저장이 끝낼 일로 남는다")

    try FileManager.default.removeItem(at: projectFile)
    try saved.write(to: projectFile)
    await model.autosaver.finishProjectWork()

    XCTAssertFalse(model.autosaver.hasProjectWork())
    XCTAssertEqual(try store.loadProject().episodes.first?.title, "바꾼 제목")
  }

  /// If an episode is being moved to the trash at quit, wait until it finishes. Otherwise the file is moved but stays in the list.
  func testQuitWaitsForTrashInProgress() async throws {
    let model = try makeModel(trashDelay: 0.3)
    let id = try await model.addEpisode()
    let trashing = Task { try await model.trashEpisode(id) }
    try await Task.sleep(for: .milliseconds(100))

    XCTAssertTrue(model.autosaver.hasProjectWork(), "옮기는 중이면 끝낼 일이 있다")
    await model.autosaver.finishProjectWork()

    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [], "기다린 뒤에는 목록에서도 빠져 있다")
    try await trashing.value
  }

  /// File moves started by ⌘Z are awaited at quit too.
  func testQuitWaitsForUndoFileMove() async throws {
    let model = try makeModel(trashDelay: 0.3)
    let undo = UndoManager()
    undo.groupsByEvent = false
    var added: EpisodeID!
    try await grouped(undo) { added = try await model.addEpisode(undoManager: undo) }

    undo.undo()

    XCTAssertTrue(model.autosaver.hasProjectWork(), "되돌리기로 파일을 옮기는 중이면 끝낼 일이 있다")
    await model.autosaver.finishProjectWork()
    XCTAssertEqual(try store.loadProject().episodes.map(\.id), [], "기다린 뒤에는 목록에서도 빠져 있다")
    XCTAssertTrue(FileManager.default.fileExists(atPath: trash.appending(path: "\(added.rawValue).md").path(percentEncoded: false)))
  }

  /// Closing the window with the episode list save still failing also asks whether to retry, as at quit.
  func testClosingWindowAsksToRetryFailedProjectSave() async throws {
    let model = try makeModel()
    let id = try await model.addEpisode()
    let projectFile = store.layout.projectFile
    let saved = try Data(contentsOf: projectFile)
    try FileManager.default.removeItem(at: projectFile)
    try FileManager.default.createDirectory(at: projectFile, withIntermediateDirectories: false)
    try Data().write(to: projectFile.appending(path: "막음"))
    await model.renameEpisodes([id: "바꾼 제목"], reason: .single)

    var asked = 0
    await WorkspaceView.finishClosing(model, saver: model.autosaver) {
      asked += 1
      // At the first prompt the user fixes the problem and chooses retry.
      try? FileManager.default.removeItem(at: projectFile)
      try? saved.write(to: projectFile)
      return asked == 1
    }

    XCTAssertEqual(asked, 1)
    XCTAssertFalse(model.autosaver.hasProjectWork())
    XCTAssertEqual(try store.loadProject().episodes.first?.title, "바꾼 제목")
  }

  /// Editing an episode restored from the trash with ⌘Z saves that content to disk.
  /// (If deletion reset the episode's change number to 0, it would be below the old number the save queue remembers, and new saves would be skipped as "old".)
  func testEditsAfterRestoringFromTrashAreSaved() async throws {
    let model = try makeModel()
    let id = try await model.addEpisode()
    let textView = ManuscriptTextView.make()
    textView.replaceAllText(with: "")
    model.autosaver.attach(textView)
    model.autosaver.begin(episode: id, version: try store.readEpisodeVersion(id))
    for word in ["하나", " 둘", " 셋"] {
      textView.insertText(word, replacementRange: NSRange(location: textView.string.utf16.count, length: 0))
      model.autosaver.textDidChange()
    }
    await model.autosaver.flush()
    XCTAssertEqual(try store.readEpisode(id), "하나 둘 셋")

    let undo = UndoManager()
    undo.groupsByEvent = false
    try await grouped(undo) { try await model.trashEpisode(id, undoManager: undo) }
    undo.undo()
    await model.finishFileUndos()
    XCTAssertEqual(model.episodes.map(\.id), [id])

    // Reopen by reading from disk like an episode switch, then edit one character.
    let version = try store.readEpisodeVersion(id)
    textView.replaceAllText(with: version.text)
    model.autosaver.begin(episode: id, version: version)
    textView.insertText(" 넷", replacementRange: NSRange(location: textView.string.utf16.count, length: 0))
    model.autosaver.textDidChange()
    await model.autosaver.flush()

    XCTAssertEqual(try store.readEpisode(id), "하나 둘 셋 넷")
    XCTAssertFalse(model.autosaver.hasUnsavedChanges)
  }

  /// "새 회차에도 쓰기": the project default goal is saved to project.json and episodes created afterwards start with that goal.
  /// Changed together with the episode goal, one ⌘Z reverts both.
  func testDefaultEpisodeGoalAppliesToNewEpisodesAndUndoesWithGoal() async throws {
    let model = try makeModel()
    let first = try await model.addEpisode()
    let undo = UndoManager()
    undo.groupsByEvent = false

    try await grouped(undo) {
      model.setDefaultEpisodeGoal(3_000, undoManager: undo)
      await model.setGoal(first, to: 3_000, undoManager: undo)
    }
    await model.finishProjectSaves()
    XCTAssertEqual(try store.loadProject().settings.defaultEpisodeGoal, 3_000)

    undo.undo()
    await model.finishProjectSaves()
    XCTAssertEqual(model.project.settings.defaultEpisodeGoal, 5_000)
    XCTAssertEqual(model.episode(first)?.goal, 5_000)
    XCTAssertEqual(try store.loadProject().settings.defaultEpisodeGoal, 5_000)

    undo.redo()
    await model.finishProjectSaves()
    let second = try await model.addEpisode()
    XCTAssertEqual(model.episode(first)?.goal, 3_000)
    XCTAssertEqual(model.episode(second)?.goal, 3_000)
  }

  func testDefaultEpisodeGoalIgnoresZero() async throws {
    let model = try makeModel()
    await model.setDefaultEpisodeGoal(0).value
    XCTAssertEqual(model.project.settings.defaultEpisodeGoal, 5_000)
  }

  /// Settings "apply to all episodes": all episode goals change and save, and one ⌘Z reverts them.
  func testSetGoalForAllEpisodesSavesAndUndoes() async throws {
    let model = try makeModel()
    let a = try await model.addEpisode()
    let b = try await model.addEpisode()
    await model.setGoal(b, to: 4_000)
    let undo = UndoManager()
    undo.groupsByEvent = false

    try await grouped(undo) { await model.setGoalForAllEpisodes(3_000, undoManager: undo) }
    XCTAssertEqual(model.episodes.map(\.goal), [3_000, 3_000])
    XCTAssertEqual(try store.loadProject().episodes.map(\.goal), [3_000, 3_000])

    undo.undo()
    await model.finishProjectSaves()
    XCTAssertEqual(model.episode(a)?.goal, 5_000)
    XCTAssertEqual(model.episode(b)?.goal, 4_000)
  }

  /// Settings looks at the most recently front project. The current project remains even when another project window closes.
  func testActiveWorkspaceKeepsLastActivatedModel() throws {
    let first = try makeModel()
    let second = try makeModel()
    let registry = ActiveWorkspace()
    registry.activate(first, undoManager: nil)
    registry.activate(second, undoManager: nil)
    registry.deactivate(first)
    XCTAssertTrue(registry.model === second)
    registry.deactivate(second)
    XCTAssertNil(registry.model)
  }
}
