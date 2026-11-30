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
