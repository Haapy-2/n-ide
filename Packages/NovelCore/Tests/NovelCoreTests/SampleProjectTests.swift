import Foundation
import Testing
@testable import NovelCore

/// Builds a sample project in build/samples/ that the user can open in Finder and a text editor.
/// Rebuilt on every test run.
struct SampleProjectTests {
  @Test func writeSampleProjectForManualInspection() throws {
    let root = TestFolder.repoRoot.appending(path: "build/samples/예시 작품.novel", directoryHint: .isDirectory)
    try? FileManager.default.removeItem(at: root)
    try FileManager.default.createDirectory(
      at: root.deletingLastPathComponent(), withIntermediateDirectories: true)

    let store = try ProjectStore.create(at: root, title: "예시 작품")
    var project = try store.loadProject()
    let episodes = [
      EpisodeMeta(title: "첫 만남", goal: 5_000),
      EpisodeMeta(title: "비 오는 날", goal: 5_000),
      EpisodeMeta(title: "", goal: 5_000),
    ]
    project.episodes = episodes
    let note = TreeItem(title: "한서윤", kind: .character)
    project.lore = [TreeItem(title: "인물", kind: .folder, children: [note])]
    project.plots = [TreeItem(title: "1부 흐름", kind: .plot)]
    try store.saveProject(project)

    try store.writeEpisode("비가 그친 골목에서 그녀를 처음 만났다.\n\n\"여기서 뭐 해요?\"", id: episodes[0].id)
    try store.writeEpisode("그날도 비가 왔다.", id: episodes[1].id)
    try store.writeEpisode("", id: episodes[2].id)
    try store.writeLore("이름: 한서윤\n특징: 우산을 들고 다니지 않는다.", id: note.id)

    #expect(try store.loadProject().episodes.count == 3)
  }
}
