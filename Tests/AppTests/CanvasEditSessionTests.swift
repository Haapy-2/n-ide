import NovelCore
import XCTest
@testable import NovelEditor

/// Canvas ⌘Z (decision 60, 15-2d): one step per edit, one step per drag, lines come back with their card,
/// and history never reaches into another canvas or across an outside reload.
@MainActor
final class CanvasEditSessionTests: XCTestCase {
  private var folder: URL!
  private var store: ProjectStore!
  private let plot = DocumentID.make()
  private let card = CanvasObject(kind: .card, frame: CanvasRect(x: 0, y: 0, width: 180, height: 100), text: "돌아온 사람")
  private let other = CanvasObject(kind: .card, frame: CanvasRect(x: 300, y: 0, width: 180, height: 100), text: "빈 집")

  override func setUp() async throws {
    let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    folder = repo.appending(path: "build/tmp/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    store = try ProjectStore.create(at: folder.appending(path: "작품.novel"), title: "x")
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
  }

  private func makeSession() async -> (CanvasEditSession, UndoManager) {
    let saver = CanvasAutosaver(
      store: store, queue: SaveQueue(retryDelays: [.milliseconds(5)]), quietDelay: .milliseconds(50),
      longestDelay: .seconds(5))
    saver.retention = { 10 }
    await saver.open(plot)
    let session = CanvasEditSession(saver: saver)
    let undo = UndoManager()
    undo.groupsByEvent = false
    session.undoManager = undo
    session.title = { "1부 흐름" }
    return (session, undo)
  }

  private func step(_ undo: UndoManager, _ body: () -> Void) {
    undo.beginUndoGrouping()
    body()
    undo.endUndoGrouping()
  }

  func testUndoAndRedoAnEdit() async {
    let (session, undo) = await makeSession()
    step(undo) { session.perform("새 카드") { $0.add(self.card) } }
    XCTAssertEqual(session.saver.canvas.objects.map(\.id), [card.id])
    XCTAssertEqual(session.saver.canvas.title, "1부 흐름", "편집할 때 플롯 제목을 캔버스에 같이 적는다(L5)")
    XCTAssertEqual(undo.undoActionName, "새 카드")
    undo.undo()
    XCTAssertTrue(session.saver.canvas.objects.isEmpty)
    undo.redo()
    XCTAssertEqual(session.saver.canvas.objects.map(\.id), [card.id])
  }

  func testRemovingACardBringsItsLineBackInOneStep() async throws {
    let (session, undo) = await makeSession()
    var line: CanvasObjectID?
    step(undo) {
      session.perform("준비") {
        $0.add(self.card)
        $0.add(self.other)
        line = $0.connect(self.card.id, to: self.other.id)
      }
    }
    step(undo) { session.perform("지우기") { $0.remove([self.card.id]) } }
    XCTAssertEqual(session.saver.canvas.objects.map(\.id), [other.id], "카드를 지우면 붙은 선도 함께")
    undo.undo()
    XCTAssertEqual(session.saver.canvas.objects.map(\.id), [card.id, other.id, try XCTUnwrap(line)])
  }

  func testADragIsOneStep() async {
    let (session, undo) = await makeSession()
    step(undo) { session.perform("새 카드") { $0.add(self.card) } }
    step(undo) {
      session.beginGesture()
      for _ in 0..<5 { session.updateGesture { $0.move([self.card.id], dx: 10, dy: 0) } }
      session.endGesture("옮기기")
    }
    XCTAssertEqual(session.saver.canvas.object(card.id)?.frame.x, 50)
    undo.undo()
    XCTAssertEqual(session.saver.canvas.object(card.id)?.frame.x, 0, "끈 것 전체가 한 번에 되돌아간다")
    XCTAssertEqual(undo.undoActionName, "새 카드")
  }

  func testNothingDuringAGestureCountsAsItsOwnStep() async {
    let (session, undo) = await makeSession()
    step(undo) { session.perform("새 카드") { $0.add(self.card) } }
    session.beginGesture()
    XCTAssertFalse(session.perform("지우기") { $0.remove([self.card.id]) }, "끄는 동안 다른 편집은 받지 않는다")
    session.endGesture("옮기기")
    XCTAssertFalse(undo.canRedo)
    XCTAssertEqual(session.saver.canvas.objects.count, 1)
  }

  func testUndoDoesNothingOnAnotherCanvas() async {
    let (session, undo) = await makeSession()
    step(undo) { session.perform("새 카드") { $0.add(self.card) } }
    await session.saver.open(DocumentID.make())
    undo.undo()
    XCTAssertTrue(session.saver.canvas.objects.isEmpty, "다른 플롯의 캔버스는 건드리지 않는다")
    XCTAssertEqual(session.saver.canvas.title, "")
  }

  func testClearHistoryForgetsEverything() async {
    let (session, undo) = await makeSession()
    step(undo) { session.perform("새 카드") { $0.add(self.card) } }
    session.clearHistory()
    XCTAssertFalse(undo.canUndo)
  }

  func testNoEditWhileReadOnly() async throws {
    let broken = store.layout.canvasFile(plot)
    try FileManager.default.createDirectory(at: broken.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("{".utf8).write(to: broken)
    let (session, undo) = await makeSession()
    XCTAssertNotNil(session.saver.readOnlyReason)
    XCTAssertFalse(session.canEdit)
    XCTAssertFalse(session.perform("새 카드") { $0.add(self.card) })
    XCTAssertFalse(undo.canUndo)
  }

  func testCardTextSplitsIntoTitleAndBody() {
    XCTAssertTrue(CanvasObjectView.split("돌아온 사람\n삼 년 만에\n돌아왔다") == ("돌아온 사람", "삼 년 만에\n돌아왔다"))
    XCTAssertTrue(CanvasObjectView.split("한 줄") == ("한 줄", ""))
    XCTAssertEqual(CanvasObjectView.accessibilityName(card), "카드 · 돌아온 사람")
    XCTAssertEqual(CanvasObjectView.accessibilityName(CanvasObject(kind: .textBox)), "글 상자")
  }

  func testPaperStartsAtTheTopLeftObject() {
    XCTAssertEqual(CanvasBoard.startOrigin(for: CanvasFile()), CGPoint(x: 40, y: 40))
    let canvas = CanvasFile(objects: [
      CanvasObject(kind: .card, frame: CanvasRect(x: 500, y: -200, width: 180, height: 100)),
      CanvasObject(kind: .textBox, frame: CanvasRect(x: 300, y: 100, width: 220, height: 44)),
    ])
    XCTAssertEqual(CanvasBoard.startOrigin(for: canvas), CGPoint(x: -260, y: 240))
  }
}
