import SwiftUI

/// Card sidebar toggle (docs/mockups/jieum.html `.icon-btn`): a bare line icon. The system toggle can't be restyled, so in
/// card style it is removed and this item takes its place. It belongs to the sidebar column's toolbar; macOS keeps it next to
/// the traffic lights when the sidebar is closed.
struct SidebarToggleItem: ToolbarContent {
  let isSidebarVisible: Bool
  let toggle: () -> Void

  private var title: String { isSidebarVisible ? "사이드바 가리기" : "사이드바 보기" }

  var body: some ToolbarContent {
    ToolbarItem(placement: .primaryAction) {
      Button(action: toggle) {
        SidebarToggleIcon()
          .stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
          .frame(width: 16, height: 16)
          .frame(width: 28, height: 28)
          .contentShape(Circle())
          // Stays level with the lowered traffic lights. Padding, not offset, so the click area moves with the icon.
          .padding(.top, isSidebarVisible ? SidebarCardBackground.topRowDrop * 2 : 0)
      }
      .buttonStyle(.plain)
      .foregroundStyle(Color.chromeText)
      .accessibilityLabel(title)
      .help(title)
    }
    // Toolbar items get a glass capsule unless it is hidden.
    .sharedBackgroundVisibility(.hidden)
  }
}

/// The mockup's SVG in a 16×16 box: a rounded frame with one divider. SF Symbol `sidebar.left` adds row ticks the mockup
/// doesn't have.
nonisolated struct SidebarToggleIcon: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path(roundedRect: CGRect(x: 1.5, y: 2.5, width: 13, height: 11), cornerRadius: 2.5, style: .circular)
    path.move(to: CGPoint(x: 6, y: 2.5))
    path.addLine(to: CGPoint(x: 6, y: 13.5))
    return path.applying(CGAffineTransform(scaleX: rect.width / 16, y: rect.height / 16))
  }
}
