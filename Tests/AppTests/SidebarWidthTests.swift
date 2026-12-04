import AppKit
import NovelCore
import SwiftUI
import XCTest

@testable import NovelEditor

@MainActor
final class SidebarWidthTests: XCTestCase {
  func testCardSidebarOpensAtTheMockupWidth() throws {
    XCTAssertEqual(try sidebarWidth(style: .card), 248)
  }

  func testEdgeSidebarOpensAtItsIdealWidth() throws {
    XCTAssertEqual(try sidebarWidth(style: .edge), 240)
  }

  /// Width of the split view's first pane in a new workspace window with no saved split position.
  private func sidebarWidth(style: SidebarStyle) throws -> CGFloat {
    let suite = "SidebarWidthTests.\(style.rawValue)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defaults.set(style.rawValue, forKey: AppSettingKey.sidebarStyle)
    defer { defaults.removePersistentDomain(forName: suite) }

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
      styleMask: [.titled, .fullSizeContentView, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let view = WorkspaceView(previewProject: ProjectFile(title: "폭")).defaultAppStorage(defaults)
    window.contentView = NSHostingView(rootView: view)
    window.orderFront(nil)

    let deadline = Date().addingTimeInterval(5)
    var width: CGFloat = 0
    repeat {
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      width = splitView(in: try XCTUnwrap(window.contentView))?.arrangedSubviews.first?.frame.width ?? 0
    } while width < WorkspaceView.sidebarMinWidth && Date() < deadline
    return width
  }

  private func splitView(in view: NSView) -> NSSplitView? {
    if let split = view as? NSSplitView { return split }
    return view.subviews.lazy.compactMap { self.splitView(in: $0) }.first
  }
}
