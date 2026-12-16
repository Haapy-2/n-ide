import Foundation
import Testing
@testable import NovelCore

/// `project.json` protection and recovery. Body files must never be deleted or changed in any case.
struct ProjectRecoveryTests {
  private func makeProject(in folder: TestFolder) throws -> (ProjectStore, ProjectFile) {
    let store = try ProjectStore.create(at: folder.url.appending(path: "달빛 아래 검.novel"), title: "달빛 아래 검")
    var project = try store.loadProject()
    project.episodes = (1...3).map { EpisodeMeta(title: "\($0)화", goal: 5_000) }
    try store.saveProject(project)
    for (index, episode) in project.episodes.enumerated() {
      try store.writeEpisode("\(index + 1)화 본문", id: episode.id)
    }
    return (store, project)
  }

  private func episodeBytes(_ store: ProjectStore) throws -> [String: Data] {
    let folder = store.layout.episodesFolder
    var result: [String: Data] = [:]
    for name in try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) {
      result[name] = try Data(contentsOf: folder.appending(path: name))
    }
    return result
  }

  private func breakProjectFile(_ store: ProjectStore) throws {
    try Data("{ \"schemaVersion\" : 1, \"title\" : \"반쯤".utf8).write(to: store.layout.projectFile)
  }

  /// Episode/note IDs become file names. IDs containing `/` or `..` would write outside the project folder, so they're treated as a broken file and go through recovery.
  @Test(arguments: ["../../밖", "a/b", "..", "a\u{0}b"])
  func idThatEscapesFolderIsTreatedAsCorrupt(_ bad: String) throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, project) = try makeProject(in: folder)
    let before = try episodeBytes(store)
    let good = project.episodes[0].id.rawValue
    let text = try String(contentsOf: store.layout.projectFile, encoding: .utf8)
    let escaped = String(data: try JSONEncoder().encode(bad), encoding: .utf8)!
    try Data(text.replacingOccurrences(of: "\"\(good)\"", with: escaped).utf8).write(to: store.layout.projectFile)
    #expect(throws: ProjectError.corruptProjectFile(store.layout.projectFile)) { try store.loadProject() }

    let (opened, recovery) = try store.open()

    #expect(recovery == .fromBackup)
    #expect(!opened.episodes.contains { $0.id.rawValue == bad })
    #expect(try episodeBytes(store) == before)
    #expect(try folder.fileNames(in: store.layout.root).contains { $0.hasPrefix("project.json.broken-") })
  }

  /// A `project.json` that exists but can't be read (permissions, a cloud file not downloaded) is not missing:
  /// recovering from `.bak` would replace the newest episode list with an older one. Refuse and touch nothing.
  @Test func unreadableProjectFileIsNotRecoveredFromBackup() throws {
    let folder = try TestFolder()
    let (store, before) = try makeProject(in: folder)
    var newer = before
    newer.episodes.append(EpisodeMeta(title: "4화", goal: 5_000))
    try store.saveProject(newer)
    let path = store.layout.projectFile.path(percentEncoded: false)
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: path)
    defer {
      try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)
      folder.remove()
    }

    #expect(throws: ProjectError.unreadableProjectFile(store.layout.projectFile)) { try store.open() }

    try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)
    #expect(try store.loadProject().episodes.count == 4, "the newest list stays in project.json")
    #expect(!(try folder.fileNames(in: store.layout.root).contains { $0.hasPrefix("project.json.broken-") }))
  }

  // MARK: - Backup

  @Test func saveKeepsPreviousGoodVersionAsBackup() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, before) = try makeProject(in: folder)
    var after = before
    after.title = "바뀐 제목"

    try store.saveProject(after)

    let backup = try JSONDecoder().decode(
      ProjectFile.self, from: Data(contentsOf: store.layout.projectBackupFile))
    #expect(backup == before)
    #expect(try store.loadProject() == after)
  }

  @Test func brokenProjectFileNeverOverwritesBackup() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, project) = try makeProject(in: folder)
    try store.saveProject(project)  // Now backup = project
    try breakProjectFile(store)

    var next = project
    next.title = "새 제목"
    try store.saveProject(next)

    let backup = try JSONDecoder().decode(
      ProjectFile.self, from: Data(contentsOf: store.layout.projectBackupFile))
    #expect(backup == project)
  }

  // MARK: - Opening and recovery

  @Test func openNormalProjectNeedsNoRecovery() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, project) = try makeProject(in: folder)

    let opened = try store.open()

    #expect(opened.project == project)
    #expect(opened.recovery == .none)
  }

  @Test func brokenProjectFileIsRestoredFromBackup() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, project) = try makeProject(in: folder)
    try store.saveProject(project)  // Backup = project
    let bodiesBefore = try episodeBytes(store)
    try breakProjectFile(store)

    let opened = try store.open()

    #expect(opened.recovery == .fromBackup)
    #expect(opened.project == project)
    #expect(try store.loadProject() == project)  // Recovered content was saved again
    #expect(try episodeBytes(store) == bodiesBefore)
    // The broken file isn't deleted; it's kept alongside.
    let names = try folder.fileNames(in: store.layout.root)
    #expect(names.contains { $0.hasPrefix("project.json.broken-") })
  }

  @Test func withoutUsableBackupListIsRebuiltFromEpisodeFiles() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, project) = try makeProject(in: folder)
    let bodiesBefore = try episodeBytes(store)
    try breakProjectFile(store)
    try Data("백업도 깨짐".utf8).write(to: store.layout.projectBackupFile)

    let opened = try store.open()

    #expect(opened.recovery == .rebuiltFromFiles)
    #expect(opened.project.title == "달빛 아래 검")  // From the folder name
    #expect(Set(opened.project.episodes.map(\.id)) == Set(project.episodes.map(\.id)))
    #expect(opened.project.episodes.allSatisfy { $0.goal == 5_000 })
    #expect(try episodeBytes(store) == bodiesBefore)
    for episode in project.episodes {
      #expect(try store.readEpisode(episode.id).hasSuffix("화 본문"))
    }
  }

  /// Episode files not in the list: excludes empty files (traces of quitting mid-creation) and listed episodes; bodies untouched.
  @Test func findsNonEmptyEpisodeFilesMissingFromList() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, project) = try makeProject(in: folder)
    let lost = EpisodeID.make()
    let empty = EpisodeID.make()
    try store.writeEpisode("백업 뒤에 쓴 회차", id: lost)
    try store.writeEpisode("", id: empty)
    let bodiesBefore = try episodeBytes(store)

    let found = try store.unlistedEpisodes(excluding: Set(project.episodes.map(\.id)))

    #expect(found == [lost])
    #expect(try episodeBytes(store) == bodiesBefore)
    #expect(try store.unlistedEpisodes(excluding: Set(project.episodes.map(\.id) + [lost])).isEmpty)
  }

  @Test func missingProjectFileIsRebuiltWhenEpisodesExist() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, project) = try makeProject(in: folder)
    try FileManager.default.removeItem(at: store.layout.projectFile)
    try FileManager.default.removeItem(at: store.layout.projectBackupFile)

    let opened = try store.open()

    #expect(opened.recovery == .rebuiltFromFiles)
    #expect(opened.project.episodes.count == project.episodes.count)
  }

  // Linux file systems ignore setting the creation date.
  #if canImport(Darwin)
  @Test func rebuiltOrderFollowsFileCreationTime() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = try ProjectStore.create(at: folder.url.appending(path: "작품.novel"), title: "x")
    // Name order and creation order are deliberately reversed.
    let ids = ["ccc", "bbb", "aaa"].map(EpisodeID.init(rawValue:))
    for (index, id) in ids.enumerated() {
      try store.writeEpisode("본문", id: id)
      let date = Date(timeIntervalSince1970: 1_000_000 + Double(index) * 60)
      try FileManager.default.setAttributes(
        [.creationDate: date], ofItemAtPath: store.layout.episodeFile(id).path(percentEncoded: false))
    }
    try FileManager.default.removeItem(at: store.layout.projectFile)

    let opened = try store.open()

    #expect(opened.project.episodes.map(\.id) == ids)
  }
  #endif

  @Test func newerVersionIsNeverRecoveredOrRewritten() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, _) = try makeProject(in: folder)
    let future = Data(#"{ "schemaVersion" : 7, "title" : "미래" }"#.utf8)
    try future.write(to: store.layout.projectFile)

    #expect(throws: ProjectError.newerSchemaVersion(found: 7, supported: ProjectFormat.currentSchemaVersion)) {
      try store.open()
    }
    #expect(try Data(contentsOf: store.layout.projectFile) == future)
  }

  @Test func folderThatIsNotAProjectIsLeftAlone() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let store = ProjectStore(root: folder.url)

    #expect(throws: ProjectError.missingProjectFile(store.layout.projectFile)) {
      try store.open()
    }
    #expect(try folder.fileNames(in: folder.url).isEmpty)
  }

  /// Even recovering twice in the same second (opening in quick succession), set-aside broken files don't overwrite each other and opening doesn't fail on a name clash.
  @Test func repeatedRecoveryKeepsEveryBrokenFile() throws {
    let folder = try TestFolder()
    defer { folder.remove() }
    let (store, project) = try makeProject(in: folder)
    try store.saveProject(project)

    for _ in 0..<3 {
      try breakProjectFile(store)
      #expect(try store.open().recovery == .fromBackup)
    }

    let broken = try folder.fileNames(in: store.layout.root).filter { $0.hasPrefix("project.json.broken-") }
    #expect(broken.count == 3)
    #expect(try store.loadProject().episodes.map(\.id) == project.episodes.map(\.id))
  }
}
