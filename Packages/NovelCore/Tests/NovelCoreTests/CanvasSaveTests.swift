import Foundation
import Testing
@testable import NovelCore

/// Canvas saving that never overwrites an outside change unseen (C5) and canvas snapshots (decision 60).
struct CanvasSaveTests {
  private func project() throws -> (TestFolder, ProjectStore) {
    let folder = try TestFolder()
    return (folder, try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x"))
  }

  private let card = CanvasObject(kind: .card, frame: CanvasRect(x: 1, y: 2, width: 30, height: 40), text: "가")

  @Test func conditionalWriteRefusesAFileChangedOutside() throws {
    let (folder, store) = try project()
    defer { folder.remove() }
    let id = DocumentID.make()
    let first = try store.writeCanvas(CanvasFile(title: "1"), id: id, ifDiskIs: nil)
    guard case .written(let baseline) = first else { Issue.record("첫 저장"); return }

    let outside = try CanvasFile(title: "밖", objects: [card]).diskData()
    try outside.write(to: store.layout.canvasFile(id))
    #expect(try store.writeCanvas(CanvasFile(title: "앱"), id: id, ifDiskIs: baseline) == .changedOnDisk)
    #expect(FileManager.default.contents(atPath: store.layout.canvasFile(id).path(percentEncoded: false)) == outside)
    #expect(try store.canvasOnDisk(id) == .canvas(CanvasFile(title: "밖", objects: [card]), outside))

    guard case .written = try store.writeCanvas(CanvasFile(title: "앱"), id: id, ifDiskIs: outside) else {
      Issue.record("밖 내용을 보고 나면 쓴다")
      return
    }
    #expect(try store.readCanvas(id).canvas.title == "앱")
  }

  @Test func brokenOrMissingFileIsNoOutsideChange() throws {
    let (folder, store) = try project()
    defer { folder.remove() }
    let id = DocumentID.make()
    guard case .written(let baseline) = try store.writeCanvas(CanvasFile(title: "1"), id: id, ifDiskIs: nil) else { return }
    try Data("{".utf8).write(to: store.layout.canvasFile(id))
    #expect(try store.canvasOnDisk(id) == .corrupt)
    guard case .written = try store.writeCanvas(CanvasFile(title: "2"), id: id, ifDiskIs: baseline) else {
      Issue.record("깨진 파일은 옆에 두고 쓴다")
      return
    }
    try FileManager.default.removeItem(at: store.layout.canvasFile(id))
    #expect(try store.canvasOnDisk(id) == .missing)
    guard case .written = try store.writeCanvas(CanvasFile(title: "3"), id: id, ifDiskIs: baseline) else {
      Issue.record("없어진 파일은 다시 쓴다")
      return
    }
  }

  @Test func wellFormedJSONOfTheWrongShapeIsBrokenNotAnOutsideChange() throws {
    let (folder, store) = try project()
    defer { folder.remove() }
    let id = DocumentID.make()
    guard case .written(let baseline) = try store.writeCanvas(CanvasFile(title: "1"), id: id, ifDiskIs: nil) else { return }
    let odd = Data(#"{"schemaVersion": 1, "title": 5, "objects": {}}"#.utf8)
    try odd.write(to: store.layout.canvasFile(id))
    #expect(try store.canvasOnDisk(id) == .corrupt)
    guard case .written = try store.writeCanvas(CanvasFile(title: "2"), id: id, ifDiskIs: baseline) else {
      Issue.record("형식이 틀린 파일도 깨진 파일처럼 옆에 두고 쓴다")
      return
    }
    #expect(try store.readCanvas(id).canvas.title == "2")
    let kept = try FileManager.default.contentsOfDirectory(at: store.layout.plotFolder, includingPropertiesForKeys: nil)
      .filter { $0.lastPathComponent.contains(".broken-") }
    #expect(kept.count == 1)
    #expect(kept.first.flatMap { FileManager.default.contents(atPath: $0.path(percentEncoded: false)) } == odd)
    #expect(FileManager.default.contents(atPath: store.layout.canvasBackupFile(id).path(percentEncoded: false)) != odd)
  }

  @Test func plainWriteKeepsAWrongShapeFileAsideNotAsTheBackup() throws {
    let (folder, store) = try project()
    defer { folder.remove() }
    let id = DocumentID.make()
    try store.writeCanvas(CanvasFile(title: "1"), id: id)
    let odd = Data(#"{"schemaVersion": 1, "objects": 3}"#.utf8)
    try odd.write(to: store.layout.canvasFile(id))
    try store.writeCanvas(CanvasFile(title: "2"), id: id)
    #expect(FileManager.default.contents(atPath: store.layout.canvasBackupFile(id).path(percentEncoded: false)) != odd)
    let kept = try FileManager.default.contentsOfDirectory(at: store.layout.plotFolder, includingPropertiesForKeys: nil)
      .filter { $0.lastPathComponent.contains(".broken-") }
    #expect(kept.count == 1)
  }

  @Test func snapshotsSortSkipRepeatsAndPruneOnlyLeave() throws {
    let (folder, store) = try project()
    defer { folder.remove() }
    let id = DocumentID.make()
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    let a = try CanvasFile(title: "a").diskData()
    let b = try CanvasFile(title: "b", objects: [card]).diskData()
    try store.writeCanvasSnapshot(a, plot: id, kind: .leave, at: date)
    #expect(try store.writeCanvasSnapshot(a, plot: id, kind: .leave, at: date, skipIfSameAsLatest: true) == nil)
    try store.writeCanvasSnapshot(b, plot: id, kind: .leave, at: date)
    try store.writeCanvasSnapshot(a, plot: id, kind: .conflict, at: date.addingTimeInterval(1))
    try store.writeCanvasSnapshot(b, plot: id, kind: .leave, at: date.addingTimeInterval(2))
    // An episode snapshot file in the same folder is not a canvas snapshot.
    try Data("x".utf8).write(to: store.layout.canvasSnapshotFolder(id).appending(path: "20270115-080000Z-leave.md"))

    let all = try store.canvasSnapshots(of: id)
    #expect(all.map(\.kind) == [.leave, .leave, .conflict, .leave])
    #expect(all[1].id.hasSuffix("-leave-2.canvas.json"))
    #expect(try store.readCanvasSnapshot(all[1]).objects == [card])
    for kind in [SnapshotKind.conflict, .external, .leave] {
      try store.writeCanvasSnapshot(a, plot: id, kind: kind, at: date.addingTimeInterval(10))
    }
    #expect(try store.canvasSnapshots(of: id).suffix(3).map(\.kind) == [.conflict, .external, .leave], "같은 초에도 찍은 순서")
    for snapshot in try store.canvasSnapshots(of: id).suffix(3) { try FileManager.default.removeItem(at: snapshot.url) }

    let pruned = try store.pruneCanvasSnapshots(of: id, keeping: 1)
    #expect(pruned == Array(all.prefix(2)))
    #expect(try store.canvasSnapshots(of: id).map(\.kind) == [.conflict, .leave], "충돌 스냅샷은 지우지 않는다")
  }
}
