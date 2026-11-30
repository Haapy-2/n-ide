import Foundation
import Testing
@testable import NovelCore

/// What counts as used before a picture may go to the Trash (G2): bodies, unsaved text, every snapshot, trashed episodes' snapshots.
struct ImageCleanupTests {
  private let a = "11111111-1111-1111-1111-111111111111.png"
  private let b = "22222222-2222-2222-2222-222222222222.jpg"
  private let c = "33333333-3333-3333-3333-333333333333.png"
  private let d = "44444444-4444-4444-4444-444444444444.heic"

  private func line(_ name: String) -> String { "![](../images/\(name))" }

  private func makeStore(_ folder: TestFolder) throws -> ProjectStore {
    try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
  }

  @Test func bodiesAndSnapshotsAreUsedAndTheRestIsUnused() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let one = EpisodeID.make(), two = EpisodeID.make()
    try store.writeEpisode("가\n\(line(a))\n나", id: one)
    try store.writeEpisode("글만", id: two)
    try store.writeSnapshot("옛 글\n\(line(b))\n\(line(a))", episode: two, kind: .auto)

    let scan = store.scanImageUse(liveTexts: [:])

    #expect(scan.isComplete)
    #expect(scan.inManuscripts == [a])
    #expect(scan.inSnapshots == [b], "본문에도 있는 그림은 원고 쪽으로만 센다")
    #expect(scan.place(of: a) == .manuscript)
    #expect(scan.place(of: b) == .snapshot)
    #expect(scan.unused([a, b, c, d]) == [c, d])
  }

  /// The editor shows `cat.png` for a `Cat.PNG` line (the default disk ignores case), so it must never be offered to the Trash.
  @Test func lineNamingTheFileInAnotherCaseKeepsIt() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let id = EpisodeID.make()
    try store.writeEpisode("본문\n![](../images/Cat.PNG)", id: id)
    let scan = store.scanImageUse(liveTexts: [:])
    #expect(scan.place(of: "cat.png") == .manuscript)
    #expect(scan.unused(["cat.png", a]) == [a])
  }

  @Test func unsavedTextWinsOverTheFile() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let id = EpisodeID.make()
    try store.writeEpisode(line(a), id: id)

    let scan = store.scanImageUse(liveTexts: [id: "방금 쓴 글\n\(line(c))"])

    #expect(scan.inManuscripts == [c])
    #expect(scan.unused([a, c]) == [a])
  }

  @Test func trashedEpisodeSnapshotsStillCount() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let gone = EpisodeID.make()
    try store.writeSnapshot(line(d), episode: gone, kind: .leave)

    let scan = store.scanImageUse(liveTexts: [:])

    #expect(scan.inSnapshots == [d])
    #expect(scan.unused([d]).isEmpty)
  }

  @Test func unreadableBodyBlocksEverything() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let id = EpisodeID.make()
    // A folder where the body file should be: it exists but can't be read as a file.
    try FileManager.default.createDirectory(at: store.layout.episodeFile(id), withIntermediateDirectories: true)

    let scan = store.scanImageUse(liveTexts: [:])

    #expect(!scan.isComplete)
    #expect(scan.unused([a, b]).isEmpty, "못 읽은 원고가 있으면 아무 그림도 안 쓴다고 하지 않는다")
  }

  @Test func missingBodyFileWithoutTextIsEmpty() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)

    let scan = store.scanImageUse(liveTexts: [:])

    #expect(scan.isComplete)
    #expect(scan.unused([a]) == [a])
  }

  @Test func nonUTF8SnapshotIsStillRead() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let id = EpisodeID.make()
    let snapshot = try #require(try store.writeSnapshot("x", episode: id, kind: .manual))
    var data = Data([0xFF, 0xFE, 0x0A])
    data.append(Data(line(b).utf8))
    try data.write(to: snapshot.url)

    let scan = store.scanImageUse(liveTexts: [:])

    #expect(scan.isComplete)
    #expect(scan.inSnapshots == [b])
  }

  /// A body file not in the list yet (adopted as a recovered episode a moment after opening) still uses its pictures.
  @Test func unlistedBodyFileCounts() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    try store.writeEpisode(line(a), id: EpisodeID.make())

    let scan = store.scanImageUse(liveTexts: [:])

    #expect(scan.unused([a]).isEmpty)
  }

  /// Materials documents, plot memos and format 2 notes can hold image lines too (decision 57).
  @Test func materialsPlotMemosAndOldNotesCount() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    try store.writeLore("인물 메모\n\(line(a))", id: DocumentID.make())
    try store.writePlotMemo("장면\n\(line(b))", id: DocumentID.make())
    try FileManager.default.createDirectory(at: store.layout.notesFolder, withIntermediateDirectories: true)
    try Data("옛 메모\n\(line(c))".utf8).write(to: store.layout.legacyNoteFile(DocumentID.make()))

    let scan = store.scanImageUse(liveTexts: [:])

    #expect(scan.unused([a, b, c]).isEmpty)
  }

  @Test func trashedEpisodeBodiesHaveTheirOwnPlace() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let trashed = folder.url.appending(path: "휴지통의 회차.md")
    try Data("\(line(c))\n\(line(a))".utf8).write(to: trashed)
    try store.writeEpisode(line(a), id: EpisodeID.make())

    let scan = store.scanImageUse(liveTexts: [:], extraBodies: [trashed])

    #expect(scan.place(of: a) == .manuscript)
    #expect(scan.place(of: c) == .trashedEpisode)
    #expect(scan.unused([a, c, d]) == [d])
  }
}
