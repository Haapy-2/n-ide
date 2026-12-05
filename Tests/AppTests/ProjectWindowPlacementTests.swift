import AppKit
import SwiftUI
import XCTest
@testable import NovelEditor

@MainActor
final class ProjectWindowPlacementTests: XCTestCase {
  private var suite: String!
  private var defaults: UserDefaults!
  private var placement: ProjectWindowPlacement!
  private var windows: [NSWindow] = []
  private let folderA = URL(filePath: "/tmp/가.novel", directoryHint: .isDirectory)
  private let folderB = URL(filePath: "/tmp/나.novel", directoryHint: .isDirectory)

  override func setUp() async throws {
    suite = "ProjectWindowPlacementTests-\(UUID().uuidString)"
    defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    placement = ProjectWindowPlacement(defaults: defaults)
  }

  override func tearDown() async throws {
    for window in windows { window.orderOut(nil) }
    windows = []
    defaults.removePersistentDomain(forName: suite)
  }

  private final class SidebarBox {
    var hidden = false
  }

  /// A plain window holding the probe, as WorkspaceView does. Returns once the deferred attach has run.
  private func makeWindow(
    _ folder: URL, _ role: WorkspaceView.Role, frame: CGRect, sidebar: SidebarBox = SidebarBox()
  ) async -> NSWindow {
    let window = NSWindow(contentRect: frame, styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.setFrame(frame, display: false)
    let binding = Binding(get: { sidebar.hidden }, set: { sidebar.hidden = $0 })
    let probe = WindowPlacementProbe.ProbeView(folder: folder, role: role, sidebarHidden: binding, placement: placement)
    window.contentView?.addSubview(probe)
    windows.append(window)
    await Task.yield()
    await settle()
    return window
  }

  private func settle() async {
    await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
  }

  func testMemoryIsKeptPerProject() {
    var memory = ProjectWindowMemory()
    memory.setFrame("10 10 800 600 0 0 1440 900 ", for: .writing)
    memory.setSidebarHidden(true, for: .design)
    memory.save(for: folderA, to: defaults)
    XCTAssertEqual(ProjectWindowMemory.load(for: folderA, from: defaults), memory)
    XCTAssertEqual(ProjectWindowMemory.load(for: folderB, from: defaults), ProjectWindowMemory())
  }

  func testSideBySideFramesSplitTheVisibleAreaWithoutGap() {
    let frames = ProjectWindowMemory.sideBySideFrames(in: CGRect(x: 0, y: 25, width: 1441, height: 850))
    XCTAssertEqual(frames.writing, CGRect(x: 0, y: 25, width: 720, height: 850))
    XCTAssertEqual(frames.design, CGRect(x: 720, y: 25, width: 721, height: 850))
  }

  /// A window opened again for the same project comes back where it was left; another project's doesn't.
  func testWindowFrameIsRememberedPerProject() async {
    let moved = CGRect(x: 120, y: 140, width: 900, height: 640)
    let first = await makeWindow(folderA, .writing, frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    first.setFrame(moved, display: false)
    first.close()

    let again = await makeWindow(folderA, .writing, frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    XCTAssertEqual(again.frame, moved)
    let other = await makeWindow(folderB, .writing, frame: CGRect(x: 0, y: 0, width: 800, height: 600))
    XCTAssertEqual(other.frame, CGRect(x: 0, y: 0, width: 800, height: 600))
  }

  /// ⌥⌘2 halves the screen and hides the writing sidebar; choosing it again puts frames and sidebar back.
  func testSideBySideTogglesAndRestores() async throws {
    let sidebar = SidebarBox()
    let writingFrame = CGRect(x: 100, y: 100, width: 900, height: 700)
    let designFrame = CGRect(x: 300, y: 150, width: 800, height: 600)
    let writing = await makeWindow(folderA, .writing, frame: writingFrame, sidebar: sidebar)
    var design: NSWindow?
    placement.toggleSideBySide(folderA) {
      Task { design = await self.makeWindow(self.folderA, .design, frame: designFrame) }
    }
    for _ in 0..<20 where design == nil { await settle() }
    let opened = try XCTUnwrap(design)
    await settle()

    let screen = try XCTUnwrap(writing.screen ?? NSScreen.main)
    let halves = ProjectWindowMemory.sideBySideFrames(in: screen.visibleFrame)
    try await waitUntil { writing.frame == halves.writing && opened.frame == halves.design }
    XCTAssertTrue(sidebar.hidden)
    XCTAssertTrue(placement.memory(for: folderA).isSideBySide)

    placement.toggleSideBySide(folderA) { XCTFail("design window is already open") }
    XCTAssertEqual(writing.frame, writingFrame)
    XCTAssertEqual(opened.frame, designFrame)
    XCTAssertFalse(sidebar.hidden)
    XCTAssertFalse(placement.memory(for: folderA).isSideBySide)
  }

  /// Closing only the design window ends side by side; closing the writing window (design follows) keeps it for next time.
  func testClosingDesignAloneEndsSideBySideButClosingProjectKeepsIt() async throws {
    let writing = await makeWindow(folderA, .writing, frame: CGRect(x: 100, y: 100, width: 900, height: 700))
    let design = await makeWindow(folderA, .design, frame: CGRect(x: 300, y: 150, width: 800, height: 600))
    placement.toggleSideBySide(folderA) {}
    XCTAssertTrue(placement.memory(for: folderA).isSideBySide)
    writing.close()
    design.close()
    XCTAssertTrue(placement.memory(for: folderA).isSideBySide)

    _ = await makeWindow(folderA, .writing, frame: CGRect(x: 100, y: 100, width: 900, height: 700))
    let designAgain = await makeWindow(folderA, .design, frame: CGRect(x: 300, y: 150, width: 800, height: 600))
    designAgain.close()
    XCTAssertFalse(placement.memory(for: folderA).isSideBySide)
  }

  func testSidebarStateIsRememberedPerWindow() {
    placement.sidebarChanged(true, folder: folderA, role: .design)
    XCTAssertTrue(placement.memory(for: folderA).designSidebarHidden)
    XCTAssertFalse(placement.memory(for: folderA).writingSidebarHidden)
  }

  private func waitUntil(_ condition: () -> Bool) async throws {
    for _ in 0..<100 where !condition() {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertTrue(condition())
  }
}
