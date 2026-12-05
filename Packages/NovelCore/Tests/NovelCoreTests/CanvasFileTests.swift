import Foundation
import Testing
@testable import NovelCore

/// Canvas format (PLAN ch.20 #2) and how damaged or newer files are handled (C3, C4, C9, F2, L8).
struct CanvasFileTests {
  private func sample() -> CanvasFile {
    let card = CanvasObject(
      kind: .card, frame: CanvasRect(x: 10, y: 20, width: 160, height: 100), text: "한서윤, 처음 등장", color: "cardYellow",
      episodes: [EpisodeID(rawValue: "e1")])
    let box = CanvasObject(kind: .textBox, frame: CanvasRect(x: 300, y: 20, width: 200, height: 40), rotation: 15, text: "1부")
    let line = CanvasObject(kind: .connector, start: .object(card.id), end: .point(x: 500, y: 300))
    return CanvasFile(title: "1부 흐름", objects: [card, box, line])
  }

  private func decode(_ json: String) throws -> CanvasFile {
    try JSONDecoder().decode(CanvasFile.self, from: Data(json.utf8))
  }

  @Test func roundTripsKeepingOrderAndLeavingDefaultsOut() throws {
    let canvas = sample()
    let data = try JSONEncoder().encode(canvas)
    #expect(try JSONDecoder().decode(CanvasFile.self, from: data) == canvas)
    let text = String(decoding: data, as: UTF8.self)
    #expect(!text.contains("\"rotation\":0"), "기본값은 적지 않는다")
    #expect(try JSONDecoder().decode(CanvasFile.self, from: data).objects.map(\.kind) == [.card, .textBox, .connector])
  }

  @Test func keepsUnknownKindsAndFieldsFromANewerApp() throws {
    let json = """
      {"schemaVersion":1,"title":"x","objects":[
        {"id":"a","kind":"sticker","x":1,"y":2,"width":3,"height":4,"tilt":{"deg":5},"pressure":[1,2]}]}
      """
    let canvas = try decode(json)
    #expect(canvas.objects[0].kind.rawValue == "sticker")
    #expect(canvas.objects[0].extra["tilt"] == .object(["deg": .number(5)]))
    let again = try JSONDecoder().decode(CanvasFile.self, from: JSONEncoder().encode(canvas))
    #expect(again == canvas)
  }

  @Test func dropsOnlyTheBrokenItems() throws {
    let json = """
      {"schemaVersion":1,"objects":[
        {"id":"a","kind":"card","x":1e12,"y":0,"width":-5,"height":10},
        {"id":"a","kind":"card"},
        {"kind":"card"},
        {"id":"b","kind":"card","x":"왼쪽"},
        {"id":"c","kind":"connector","start":{"object":"a"},"end":{"object":"없음"}},
        {"id":"d","kind":"connector","start":{"object":"a"},"end":{"x":1,"y":2}}]}
      """
    let read = try decode(json).repaired()
    #expect(read.changed)
    #expect(read.canvas.objects.map(\.id.rawValue) == ["a", "d"])
    #expect(read.canvas.objects[0].frame == CanvasRect(x: CanvasFile.coordinateLimit, y: 0, width: 0, height: 10))
    #expect(try decode(#"{"schemaVersion":1,"objects":[{"id":"a","kind":"card"}]}"#).repaired().changed == false)
  }

  @Test func repairDropsLinesLeftHangingByOtherDroppedLines() throws {
    let json = """
      {"schemaVersion":1,"objects":[
        {"id":"a","kind":"card"},
        {"id":"c","kind":"connector","start":{"object":"a"},"end":{"object":"없음"}},
        {"id":"e","kind":"connector","start":{"object":"c"},"end":{"x":1,"y":2}},
        {"id":"f","kind":"connector","start":{"object":"a"},"end":{"x":1e12,"y":0}}]}
      """
    let read = try decode(json).repaired()
    #expect(read.canvas.objects.map(\.id.rawValue) == ["a", "f"])
    #expect(read.canvas.objects[1].end == .point(x: CanvasFile.coordinateLimit, y: 0))
    let farEnd = #"{"schemaVersion":1,"objects":[{"id":"a","kind":"card"},"#
      + #"{"id":"f","kind":"connector","start":{"object":"a"},"end":{"x":1e12,"y":0}}]}"#
    #expect(try decode(farEnd).repaired().changed, "끝 좌표를 당긴 것도 고친 것")
  }

  @Test func unknownKindWithEndsKeepsItsFrame() throws {
    let json = #"{"schemaVersion":1,"objects":[{"id":"s","kind":"arrowSticker","x":10,"y":20,"width":30,"height":40,"start":{"x":1,"y":2}}]}"#
    let canvas = try decode(json)
    let again = try JSONDecoder().decode(CanvasFile.self, from: JSONEncoder().encode(canvas))
    #expect(again.objects[0].frame == CanvasRect(x: 10, y: 20, width: 30, height: 40))
  }

  // MARK: - Files

  @Test func newPlotHasNoFileUntilSaved() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
    let id = DocumentID.make()
    let read = try store.readCanvas(id)
    #expect(read.how == .new)
    #expect(!FileManager.default.fileExists(atPath: store.layout.canvasFile(id).path(percentEncoded: false)))

    let canvas = sample()
    try store.writeCanvas(canvas, id: id)
    #expect(try store.readCanvas(id) == (canvas, .loaded(repaired: false)))
  }

  @Test func brokenFileIsKeptAndTheBackupUsed() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
    let id = DocumentID.make()
    var first = sample()
    try store.writeCanvas(first, id: id)
    first.title = "두 번째"
    try store.writeCanvas(first, id: id)
    try Data("{\"schemaVersion\":1,\"objects\":[".utf8).write(to: store.layout.canvasFile(id))

    let read = try store.readCanvas(id)
    #expect(read.how == .fromBackup)
    #expect(read.canvas.title == "1부 흐름", "직전 저장본")
    let names = try folder.fileNames(in: store.layout.plotFolder)
    #expect(names.contains { $0.hasPrefix("\(id.rawValue).canvas.json.broken-") }, "깨진 파일은 지우지 않는다")
  }

  @Test func brokenWithoutBackupThrowsAndWritesNothing() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
    let id = DocumentID.make()
    try FileManager.default.createDirectory(at: store.layout.plotFolder, withIntermediateDirectories: true)
    let broken = Data("엉망".utf8)
    try broken.write(to: store.layout.canvasFile(id))
    #expect(throws: ProjectError.corruptCanvas(store.layout.canvasFile(id))) { try store.readCanvas(id) }
    #expect(FileManager.default.contents(atPath: store.layout.canvasFile(id).path(percentEncoded: false)) == broken)
  }

  @Test func newerFormatIsNeverOverwritten() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
    let id = DocumentID.make()
    try FileManager.default.createDirectory(at: store.layout.plotFolder, withIntermediateDirectories: true)
    let newer = Data(#"{"schemaVersion":99,"objects":[]}"#.utf8)
    try newer.write(to: store.layout.canvasFile(id))
    let error = ProjectError.newerSchemaVersion(found: 99, supported: CanvasFile.currentSchemaVersion)
    #expect(throws: error) { try store.readCanvas(id) }
    #expect(throws: error) { try store.writeCanvas(sample(), id: id) }
    #expect(FileManager.default.contents(atPath: store.layout.canvasFile(id).path(percentEncoded: false)) == newer)
  }

  @Test func unreadableFileIsLeftAlone() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
    let id = DocumentID.make()
    try store.writeCanvas(sample(), id: id)
    let file = store.layout.canvasFile(id)
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path(percentEncoded: false))
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path(percentEncoded: false)) }
    #expect(throws: ProjectError.unreadableCanvas(file)) { try store.readCanvas(id) }
    #expect(throws: ProjectError.unreadableCanvas(file)) { try store.writeCanvas(CanvasFile(), id: id) }
  }
}
