import AppKit
import NovelCore
import SwiftUI
import XCTest

@testable import NovelEditor

@MainActor
final class SidebarDividerTests: XCTestCase {
  func testCardSidebarHidesTheSplitDivider() throws {
    XCTAssertEqual(try dividers(style: .card).map { $0.layer?.mask != nil }, [true, true])
  }

  func testEdgeSidebarKeepsTheSplitDivider() throws {
    XCTAssertEqual(try dividers(style: .edge).map { $0.layer?.mask != nil }, [false, false])
  }

  /// A fully transparent divider loses the resize cursor, so hiding must leave the alpha alone.
  func testHiddenDividerKeepsItsAlpha() throws {
    XCTAssertEqual(try dividers(style: .card).map(\.alphaValue), [1, 1])
  }

  /// Divider and shadow views of a workspace window once settled. Uses a throwaway defaults suite for the sidebar style.
  private func dividers(style: SidebarStyle) throws -> [NSView] {
    let suite = "SidebarDividerTests.\(style.rawValue)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defaults.set(style.rawValue, forKey: AppSettingKey.sidebarStyle)
    defer { defaults.removePersistentDomain(forName: suite) }

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
      styleMask: [.titled, .fullSizeContentView, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let view = WorkspaceView(previewProject: ProjectFile(title: "구분선")).defaultAppStorage(defaults)
    window.contentView = NSHostingView(rootView: view)
    window.orderFront(nil)

    let hidden = style == .card
    let deadline = Date().addingTimeInterval(5)
    var found: [NSView] = []
    repeat {
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      found = allDividers(in: try XCTUnwrap(window.contentView))
    } while (found.isEmpty || found.contains { ($0.layer?.mask != nil) != hidden }) && Date() < deadline
    return found
  }

  private func allDividers(in view: NSView) -> [NSView] {
    let own = SplitDividerVisibility.dividerClassNames.contains(view.className) ? [view] : []
    return own + view.subviews.flatMap { allDividers(in: $0) }
  }
}
