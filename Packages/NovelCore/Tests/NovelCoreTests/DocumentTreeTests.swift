import Foundation
import Testing
@testable import NovelCore

/// Format 3: materials and plot trees in `project.json`, the 2 → 3 migration, and reading old note bodies.
struct DocumentTreeTests {
  private func makeStore(_ folder: TestFolder) throws -> ProjectStore {
    try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
  }

  /// Format 2 notes become materials documents with the same ID and title; their bodies are still readable from `notes/`.
  /// The first save goes to `lore/` and the old file stays (body files are never deleted).
  @Test func format2NotesBecomeMaterialsDocuments() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let id = "aaaaaaaa-0000-0000-0000-000000000001"
    let old = #"""
      { "schemaVersion" : 2, "title" : "옛 작품", "episodes" : [], "groups" : [],
        "notes" : [ { "id" : "\#(id)", "title" : "주인공" } ], "settings" : { "defaultEpisodeGoal" : 5000 } }
      """#
    try Data(old.utf8).write(to: store.layout.projectFile)
    try FileManager.default.createDirectory(at: store.layout.notesFolder, withIntermediateDirectories: true)
    try Data("이름: 한서윤".utf8).write(to: store.layout.legacyNoteFile(DocumentID(rawValue: id)))

    let project = try store.loadProject()

    #expect(project.schemaVersion == 3)
    #expect(project.lore == [TreeItem(id: DocumentID(rawValue: id), title: "주인공", kind: .document)])
    #expect(project.plots.isEmpty)
    #expect(try store.readLore(DocumentID(rawValue: id)) == "이름: 한서윤")

    try store.writeLore("이름: 한서윤\n나이: 19", id: DocumentID(rawValue: id))
    #expect(try store.readLore(DocumentID(rawValue: id)) == "이름: 한서윤\n나이: 19")
    #expect(try String(contentsOf: store.layout.legacyNoteFile(DocumentID(rawValue: id)), encoding: .utf8) == "이름: 한서윤")

    try store.saveProject(project)
    let saved = try String(contentsOf: store.layout.projectFile, encoding: .utf8)
    #expect(!saved.contains("\"notes\""), "형식 3에는 notes를 쓰지 않는다")
    #expect(try store.loadProject() == project)
  }

  /// Nested folders, links and a kind from a newer app survive a save unchanged (PLAN ch.20 F2).
  @Test func treesRoundTripWithUnknownKinds() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let episode = EpisodeID.make()
    var project = try store.loadProject()
    project.lore = [
      TreeItem(title: "인물", kind: .folder, children: [
        TreeItem(title: "한서윤", kind: .character, episodes: [episode]),
        TreeItem(title: "조연", kind: .folder),
      ]),
      TreeItem(title: "도시 지도", kind: .world),
      TreeItem(title: "새 앱이 만든 것", kind: .init(rawValue: "timeline")),
    ]
    project.plots = [TreeItem(title: "1부", kind: .plot)]

    try store.saveProject(project)
    let loaded = try store.loadProject()

    #expect(loaded == project)
    #expect(loaded.lore[0].children?[1].children == [], "빈 폴더도 폴더로 남는다")
    #expect(loaded.lore[2].kind.rawValue == "timeline")
    #expect(DocumentTree.documents(in: loaded.lore).map(\.title) == ["한서윤", "도시 지도", "새 앱이 만든 것"])
  }

  /// An ID listed twice (hand edits, sync glitches), even across the two trees, keeps only its first place.
  @Test func duplicateIDsKeepTheFirstAcrossBothTrees() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let json = #"""
      { "schemaVersion" : 3, "title" : "x", "episodes" : [], "groups" : [], "settings" : { "defaultEpisodeGoal" : 5000 },
        "lore" : [ { "id" : "a", "title" : "폴더", "kind" : "folder", "children" : [ { "id" : "b", "title" : "첫째", "kind" : "character" } ] },
                   { "id" : "b", "title" : "둘째", "kind" : "character" } ],
        "plots" : [ { "id" : "b", "title" : "셋째", "kind" : "plot" }, { "id" : "c", "title" : "플롯", "kind" : "plot" } ] }
      """#
    try Data(json.utf8).write(to: store.layout.projectFile)

    let project = try store.loadProject()

    #expect(project.lore.map(\.title) == ["폴더"])
    #expect(project.lore[0].children?.map(\.title) == ["첫째"])
    #expect(project.plots.map(\.title) == ["플롯"])
  }

  /// When both `project.json` and `.bak` are broken, materials and plots come back from their files (untitled, without folders).
  @Test func rebuildFindsMaterialsAndPlots() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)
    let lore = DocumentID.make()
    let plot = DocumentID.make()
    let old = DocumentID.make()
    try store.writeLore("인물", id: lore)
    try store.writePlotMemo("흐름", id: plot)
    try FileManager.default.createDirectory(at: store.layout.notesFolder, withIntermediateDirectories: true)
    try Data("옛 메모".utf8).write(to: store.layout.legacyNoteFile(old))
    try Data("깨짐".utf8).write(to: store.layout.projectFile)

    let project = try store.open().project

    #expect(Set(project.lore.map(\.id)) == [lore, old])
    #expect(project.lore.allSatisfy { $0.kind == .document })
    #expect(project.plots.map(\.id) == [plot])
  }

  /// A format 3 project is refused by a format 2 app; check the file really says 3.
  @Test func newProjectsAreWrittenAsFormat3() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try makeStore(folder)

    let saved = try String(contentsOf: store.layout.projectFile, encoding: .utf8)

    #expect(saved.contains("\"schemaVersion\" : 3"))
    #expect(saved.contains("\"lore\" : ["))
    #expect(saved.contains("\"plots\" : ["))
  }
}

/// Tree edits used by the sidebar. Nothing inside a folder is ever lost by these.
struct DocumentTreeEditTests {
  private let a = TreeItem(id: .init(rawValue: "a"), title: "인물", kind: .folder, children: [
    TreeItem(id: .init(rawValue: "a1"), title: "한서윤", kind: .character),
    TreeItem(id: .init(rawValue: "a2"), title: "조연", kind: .folder, children: [
      TreeItem(id: .init(rawValue: "a21"), title: "도윤", kind: .character),
    ]),
  ])
  private let b = TreeItem(id: .init(rawValue: "b"), title: "도시", kind: .world)
  private var tree: [TreeItem] { [a, b] }
  private func id(_ raw: String) -> DocumentID { DocumentID(rawValue: raw) }
  private func titles(_ items: [TreeItem]) -> [String] {
    items.flatMap { [$0.title] + titles($0.children ?? []).map { "  " + $0 } }
  }

  @Test func insertIntoFolderOrTopLevel() {
    let new = TreeItem(id: id("n"), title: "새", kind: .document)
    #expect(titles(DocumentTree.inserting(new, at: .init(parent: id("a2"), index: 0), in: tree))
      == ["인물", "  한서윤", "  조연", "    새", "    도윤", "도시"])
    #expect(titles(DocumentTree.inserting(new, at: .init(parent: nil, index: 99), in: tree)).last == "새")
    #expect(titles(DocumentTree.inserting(new, at: .init(parent: id("b"), index: 0), in: tree)).first == "새",
      "폴더가 아닌 곳에는 넣지 않고 맨 위 단계로")
  }

  @Test func removeReturnsPlaceSoUndoCanPutItBack() throws {
    let result = try #require(DocumentTree.removing(id("a2"), from: tree))
    #expect(result.place == .init(parent: id("a"), index: 1))
    #expect(result.removed.children?.map(\.title) == ["도윤"])
    #expect(titles(result.items) == ["인물", "  한서윤", "도시"])
    #expect(DocumentTree.inserting(result.removed, at: result.place, in: result.items) == tree)
  }

  @Test func moveRefusesItselfAndItsInside() {
    #expect(DocumentTree.moving(id("a"), into: id("a2"), in: tree) == tree)
    #expect(DocumentTree.moving(id("a"), into: id("a"), in: tree) == tree)
    #expect(DocumentTree.moving(id("b"), into: id("a1"), in: tree) == tree, "문서 안으로는 옮기지 않는다")
    #expect(titles(DocumentTree.moving(id("b"), into: id("a2"), in: tree))
      == ["인물", "  한서윤", "  조연", "    도윤", "    도시"])
    #expect(titles(DocumentTree.moving(id("a21"), into: nil, in: tree)) == ["인물", "  한서윤", "  조연", "도시", "도윤"])
  }

  @Test func moveToPlaceCountsIndexBeforeTheMove() {
    #expect(titles(DocumentTree.moving(id("b"), to: .init(parent: nil, index: 0), in: tree))
      == ["도시", "인물", "  한서윤", "  조연", "    도윤"])
    #expect(titles(DocumentTree.moving(id("a1"), to: .init(parent: id("a"), index: 2), in: tree))
      == ["인물", "  조연", "    도윤", "  한서윤", "도시"], "같은 폴더 안에서 아래로")
    #expect(titles(DocumentTree.moving(id("b"), to: .init(parent: id("a"), index: 1), in: tree))
      == ["인물", "  한서윤", "  도시", "  조연", "    도윤"])
    #expect(titles(DocumentTree.moving(id("a21"), to: .init(parent: nil, index: 1), in: tree))
      == ["인물", "  한서윤", "  조연", "도윤", "도시"], "폴더 밖으로")
    #expect(DocumentTree.moving(id("a"), to: .init(parent: id("a2"), index: 0), in: tree) == tree, "자기 안으로는 안 간다")
    #expect(DocumentTree.moving(id("a2"), to: .init(parent: id("a1"), index: 0), in: tree) == tree, "문서 안으로는 안 간다")
  }

  @Test func ungroupKeepsContentsInPlace() {
    #expect(titles(DocumentTree.ungrouping(id("a"), in: tree)) == ["한서윤", "조연", "  도윤", "도시"])
    #expect(DocumentTree.ungrouping(id("b"), in: tree) == tree, "문서는 풀지 않는다")
  }

  @Test func renameAndFolderChoices() {
    #expect(DocumentTree.item(id("a21"), in: DocumentTree.renaming(id("a21"), to: "도윤(형)", in: tree))?.title == "도윤(형)")
    #expect(DocumentTree.folders(in: tree, excluding: id("a2")).map(\.item.title) == ["인물"])
    #expect(DocumentTree.folders(in: tree).map(\.depth) == [0, 1])
  }
}

struct UnlistedDocumentTests {
  @Test func findsNonEmptyFilesMissingFromEachTree() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
    let listed = DocumentID.make()
    let lost = DocumentID.make()
    let plot = DocumentID.make()
    try store.writeLore("있음", id: listed)
    try store.writeLore("목록 밖", id: lost)
    try store.writeLore("", id: DocumentID.make())
    try store.writePlotMemo("흐름", id: plot)

    #expect(try store.unlistedDocuments(in: .lore, excluding: [listed]) == [lost])
    #expect(try store.unlistedDocuments(in: .plots, excluding: []) == [plot])
    #expect(store.existingFiles(of: lost, in: .lore) == [store.layout.loreFile(lost)])
  }
}

/// Materials documents and plot memos go through the episode-keyed body functions once registered (decision 58).
struct BodyLocationTests {
  @Test func registeredDocumentsReadAndWriteTheirOwnFiles() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
    let lore = TreeItem(title: "인물", kind: .character)
    let plot = TreeItem(title: "1부", kind: .plot)
    var project = try store.loadProject()
    project.lore = [TreeItem(title: "폴더", kind: .folder, children: [lore])]
    project.plots = [plot]
    store.bodies.update(from: project)

    let written = try store.writeEpisode("설정 VERIFY", id: lore.id.bodyID, ifUnchangedSince: nil)
    try store.writeEpisode("흐름", id: plot.id.bodyID)

    #expect(try store.readLore(lore.id) == "설정 VERIFY")
    #expect(try store.readPlotMemo(plot.id) == "흐름")
    #expect(try store.readEpisodeVersion(lore.id.bodyID).text == "설정 VERIFY")
    if case .written(let version) = written {
      #expect(try store.checkEpisode(lore.id.bodyID, against: version) == .unchanged(version))
    }
    #expect(!FileManager.default.fileExists(atPath: store.layout.episodeFile(lore.id.bodyID).path(percentEncoded: false)),
      "회차 폴더에 쓰면 안 된다")
    #expect(try FileManager.default.contentsOfDirectory(atPath: store.layout.episodesFolder.path(percentEncoded: false)).isEmpty)
  }

  /// A format 2 note is read from `notes/` and its first save goes to `lore/`; the old file stays.
  @Test func migratedNoteIsReadFromNotesAndSavedToLore() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
    try FileManager.default.removeItem(at: store.layout.loreFolder)
    let note = TreeItem(title: "옛 메모", kind: .document)
    var project = try store.loadProject()
    project.lore = [note]
    store.bodies.update(from: project)
    try FileManager.default.createDirectory(at: store.layout.notesFolder, withIntermediateDirectories: true)
    try Data("옛 본문".utf8).write(to: store.layout.legacyNoteFile(note.id))

    let read = try store.readEpisodeVersion(note.id.bodyID)
    #expect(read.text == "옛 본문")
    let result = try store.writeEpisode("고친 본문", id: note.id.bodyID, ifUnchangedSince: read)

    guard case .written = result else {
      Issue.record("써져야 한다")
      return
    }
    #expect(try store.readLore(note.id) == "고친 본문")
    #expect(try String(contentsOf: store.layout.legacyNoteFile(note.id), encoding: .utf8) == "옛 본문")
    #expect(try store.readEpisode(note.id.bodyID) == "고친 본문")
  }
}
