import AppKit
import NovelCore
import SwiftUI
import XCTest

@testable import NovelEditor

@MainActor
final class SidebarDividerTests: XCTestCase {
  func testCardSidebarHidesTheSplitDivider() throws {
    XCTAssertEqual(try dividerAlphas(style: .card), [0, 0])
  }

  func testEdgeSidebarKeepsTheSplitDivider() throws {
    XCTAssertEqual(try dividerAlphas(style: .edge), [1, 1])
  }

  /// Alpha of the divider and shadow views of a workspace window. Uses a throwaway defaults suite for the sidebar style.
  private func dividerAlphas(style: SidebarStyle) throws -> [CGFloat] {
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

    let expected: CGFloat = style == .card ? 0 : 1
    let deadline = Date().addingTimeInterval(5)
    var alphas: [CGFloat] = []
    repeat {
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      alphas = dividers(in: try XCTUnwrap(window.contentView)).map(\.alphaValue)
    } while (alphas.isEmpty || alphas.contains { $0 != expected }) && Date() < deadline
    return alphas
  }

  private func dividers(in view: NSView) -> [NSView] {
    let own = SplitDividerVisibility.dividerClassNames.contains(view.className) ? [view] : []
    return own + view.subviews.flatMap { dividers(in: $0) }
  }
}
