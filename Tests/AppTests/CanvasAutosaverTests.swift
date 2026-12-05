import NovelCore
import XCTest
@testable import NovelEditor

/// Canvas saving (PLAN ch.20 #5 C1, C2, C5, decision 60). Losing cards is losing work, so failure paths are checked too.
@MainActor
final class CanvasAutosaverTests: XCTestCase {
  private var folder: URL!
  private var store: ProjectStore!
  private let plot = DocumentID.make()
  private let card = CanvasObject(kind: .card, frame: CanvasRect(x: 10, y: 20, width: 160, height: 100), text: "한서윤")

  override func setUp() async throws {
    let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    folder = repo.appending(path: "build/tmp/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    store = try ProjectStore.create(at: folder.appending(path: "작품.novel"), title: "x")
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
  }

  private func saver(quiet: Duration = .milliseconds(50), longest: Duration = .seconds(5)) -> CanvasAutosaver {
    let saver = CanvasAutosaver(
      store: store, queue: SaveQueue(retryDelays: [.milliseconds(5)]), quietDelay: quiet, longestDelay: longest)
    saver.retention = { 10 }
    return saver
  }

  private func onDisk() throws -> CanvasFile? {
    guard case .canvas(let canvas, _) = try store.canvasOnDisk(plot) else { return nil }
    return canvas
  }

  private func writeOutside(_ canvas: CanvasFile) throws {
    try canvas.diskData().write(to: store.layout.canvasFile(plot))
  }

  private func waitUntil(_ condition: () throws -> Bool, timeout: Duration = .seconds(3)) async rethrows -> Bool {
    let end = ContinuousClock.now + timeout
    while ContinuousClock.now < end {
      if try condition() { return true }
      try? await Task.sleep(for: .milliseconds(10))
    }
    return try condition()
  }

  func testNothingIsSavedDuringADragAndItLandsAfter() async throws {
    let saver = saver()
    await saver.open(plot)
    saver.beginDrag()
    saver.edit { $0.add(self.card) }
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertNil(try onDisk(), "끄는 동안 저장 안 함")
    saver.edit { $0.move([self.card.id], dx: 5, dy: 0) }
    saver.endDrag()
    let landed = try await waitUntil { try onDisk()?.objects.first?.frame.x == 15 }
    XCTAssertTrue(landed)
    XCTAssertFalse(saver.hasUnsavedChanges)
    XCTAssertEqual(saver.status, .idle)
  }

  func testSteadyEditsStillSaveWithinTheLongestDelay() async throws {
    let saver = saver(quiet: .milliseconds(150), longest: .milliseconds(300))
    await saver.open(plot)
    saver.edit { $0.add(self.card) }
    var savedWhileTyping = false
    for step in 0..<40 {
      saver.edit { $0.setText("글 \(step)", of: self.card.id) }
      try await Task.sleep(for: .milliseconds(25))
      if try onDisk() != nil { savedWhileTyping = true }
    }
    XCTAssertTrue(savedWhileTyping, "1초 쉼이 없어도 최대 시간 안에 저장")
  }

  func testLeaveSnapshotOnlyWhenTheCanvasChanged() async throws {
    let saver = saver()
    await saver.open(plot)
    await saver.close()
    XCTAssertEqual(try store.canvasSnapshots(of: plot).count, 0, "고치지 않았으면 스냅샷 없음")

    await saver.open(plot)
    saver.edit { $0.add(self.card) }
    let otherPlot = DocumentID.make()
    await saver.open(otherPlot)
    XCTAssertEqual(try onDisk()?.objects, [card], "다른 플롯으로 옮기기 전에 저장")
    let snapshots = try store.canvasSnapshots(of: plot)
    XCTAssertEqual(snapshots.map(\.kind), [.leave])
    XCTAssertEqual(try store.readCanvasSnapshot(snapshots[0]).objects, [card])

    await saver.open(plot)
    await saver.close()
    XCTAssertEqual(try store.canvasSnapshots(of: plot).count, 1)
  }

  func testOutsideChangeIsLoadedWhenTheAppHasNoEdits() async throws {
    try store.writeCanvas(CanvasFile(title: "앱"), id: plot)
    let saver = saver()
    await saver.open(plot)
    try writeOutside(CanvasFile(title: "아이패드", objects: [card]))
    await saver.checkDisk()
    XCTAssertEqual(saver.canvas.objects, [card])
    XCTAssertEqual(saver.reloadCount, 1)
    XCTAssertNil(saver.conflict)

    saver.edit { $0.setText("이어서", of: self.card.id) }
    await saver.flush()
    XCTAssertEqual(try onDisk()?.objects.first?.text, "이어서", "다시 읽은 뒤에는 그 위에 저장")
  }

  func testSaveNeverCoversAnOutsideChangeAndTheUserChooses() async throws {
    try store.writeCanvas(CanvasFile(title: "앱"), id: plot)
    let saver = saver(quiet: .seconds(60))
    await saver.open(plot)
    saver.edit { $0.add(self.card) }
    let outside = CanvasFile(title: "아이패드")
    try writeOutside(outside)
    await saver.flush()

    XCTAssertEqual(saver.conflict?.disk, outside)
    XCTAssertEqual(try onDisk(), outside, "밖에서 바꾼 것을 덮지 않음")
    XCTAssertEqual(try store.canvasSnapshots(of: plot).map(\.kind), [.conflict])
    XCTAssertTrue(saver.hasUnsavedChanges)

    await saver.keepAppVersion()
    XCTAssertNil(saver.conflict)
    XCTAssertEqual(try onDisk()?.objects, [card])
    XCTAssertEqual(try store.canvasSnapshots(of: plot).map(\.kind), [.conflict, .external])
  }

  func testUsingTheOutsideVersionKeepsTheAppsInASnapshot() async throws {
    try store.writeCanvas(CanvasFile(title: "앱"), id: plot)
    let saver = saver(quiet: .seconds(60))
    await saver.open(plot)
    saver.edit { $0.add(self.card) }
    try writeOutside(CanvasFile(title: "아이패드"))
    await saver.checkDisk()
    XCTAssertNotNil(saver.conflict)

    saver.useDiskVersion()
    XCTAssertEqual(saver.canvas.title, "아이패드")
    XCTAssertFalse(saver.hasUnsavedChanges)
    let kept = try store.canvasSnapshots(of: plot)
    XCTAssertEqual(kept.map(\.kind), [.conflict])
    XCTAssertEqual(try store.readCanvasSnapshot(kept[0]).objects, [card])
  }

  func testNewerFormatOpensReadOnlyAndIsNeverWritten() async throws {
    try FileManager.default.createDirectory(at: store.layout.plotFolder, withIntermediateDirectories: true)
    let newer = Data(#"{"schemaVersion":99,"objects":[]}"#.utf8)
    try newer.write(to: store.layout.canvasFile(plot))
    let saver = saver()
    await saver.open(plot)
    XCTAssertNotNil(saver.readOnlyReason)
    XCTAssertFalse(saver.edit { $0.add(self.card) })
    await saver.close()
    XCTAssertEqual(FileManager.default.contents(atPath: store.layout.canvasFile(plot).path(percentEncoded: false)), newer)
  }

  func testQuitWaitsForEditsUntilLeaveFinishes() async throws {
    let saver = saver(quiet: .seconds(60))
    await saver.open(plot)
    XCTAssertFalse(saver.hasWorkBeforeQuit)
    saver.edit { $0.add(self.card) }
    XCTAssertTrue(saver.hasWorkBeforeQuit)
    XCTAssertTrue(CanvasAutosaverRegistry.shared.all.contains { $0 === saver })
    await saver.leave()
    XCTAssertFalse(saver.hasWorkBeforeQuit)
    XCTAssertEqual(try onDisk()?.objects, [card])
  }
}
