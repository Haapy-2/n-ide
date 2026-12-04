import NovelCore
import XCTest
@testable import NovelEditor

@MainActor
final class OpenProjectsTests: XCTestCase {
  private var folder: URL!
  private var store: ProjectStore!

  override func setUp() async throws {
    let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    folder = repo.appending(path: "build/tmp/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    store = try ProjectStore.create(at: folder.appending(path: "작품.novel"), title: "x")
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
  }

  private func makeModel() throws -> ProjectModel {
    ProjectModel(project: try store.loadProject(), store: store, autosaveDelay: .seconds(60))
  }

  /// The design window looks its project up here and closes when it's gone (W4).
  func testDesignWindowLosesProjectWhenWritingWindowCloses() throws {
    let projects = OpenProjects()
    let url = ProjectLauncher.windowValue(for: folder.appending(path: "작품.novel"))
    let model = try makeModel()
    projects.open(model, at: url)
    XCTAssertTrue(projects.model(at: url) === model)
    projects.close(model, at: url)
    XCTAssertNil(projects.model(at: url))
  }

  /// Reopening the same folder before the old window's close arrives: the late close must not drop the new window's project.
  func testLateCloseOfOldWindowKeepsNewOne() throws {
    let projects = OpenProjects()
    let url = ProjectLauncher.windowValue(for: folder.appending(path: "작품.novel"))
    let old = try makeModel()
    let new = try makeModel()
    projects.open(old, at: url)
    projects.open(new, at: url)
    projects.close(old, at: url)
    XCTAssertTrue(projects.model(at: url) === new)
  }
}
