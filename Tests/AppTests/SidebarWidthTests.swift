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

  /// The limits are what stop a drag; they are lost when another modifier wraps the column width.
  func testSidebarKeepsItsWidthLimits() throws {
    for style in SidebarStyle.allCases {
      XCTAssertEqual(try widths(style: style, draggingTo: [100, 900]), [WorkspaceView.sidebarMinWidth, 340], "\(style)")
    }
  }

  /// Width of the split view's first pane in a new workspace window with no saved split position.
  private func sidebarWidth(style: SidebarStyle) throws -> CGFloat {
    try withSplitView(style: style) { $0.arrangedSubviews[0].frame.width }
  }

  /// Sidebar width after putting the divider at each position, as a drag would.
  private func widths(style: SidebarStyle, draggingTo positions: [CGFloat]) throws -> [CGFloat] {
    try withSplitView(style: style) { split in
      positions.map { position in
        split.setPosition(position, ofDividerAt: 0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        return split.arrangedSubviews[0].frame.width
      }
    }
  }

  private func withSplitView<T>(style: SidebarStyle, _ body: (NSSplitView) -> T) throws -> T {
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
    var split: NSSplitView?
    repeat {
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      split = splitView(in: try XCTUnwrap(window.contentView))
    } while (split?.arrangedSubviews.first?.frame.width ?? 0) < WorkspaceView.sidebarMinWidth && Date() < deadline
    return body(try XCTUnwrap(split))
  }

  private func splitView(in view: NSView) -> NSSplitView? {
    if let split = view as? NSSplitView { return split }
    return view.subviews.lazy.compactMap { self.splitView(in: $0) }.first
  }
}
