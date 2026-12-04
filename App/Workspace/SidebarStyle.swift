import SwiftUI

/// Sidebar look (Settings › General › 사이드바). Order is the order in Settings.
enum SidebarStyle: String, CaseIterable {
  /// System split-view sidebar, full window height with a divider
  case edge
  /// Rounded glass panel floating inside the window
  case card

  var title: String {
    switch self {
    case .edge: "엣지"
    case .card: "카드"
    }
  }
}

/// Card style: covers the system sidebar background with paper and draws a rounded glass panel on it.
/// The card starts below the toolbar: the system sidebar toggle is pinned to the column's right edge and the title-bar area
/// takes all clicks, so the traffic lights and the toggle stay on the paper above the card instead of overlapping its border.
struct SidebarCardBackground: ViewModifier {
  let style: SidebarStyle

  private static let inset: CGFloat = 8
  private static let cornerRadius: CGFloat = 12

  private var card: RoundedRectangle {
    RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
  }

  func body(content: Content) -> some View {
    switch style {
    case .edge:
      content
    case .card:
      content
        // Section dividers run edge to edge; clipping stops them at the card border.
        .mask {
          card
            .padding([.horizontal, .bottom], Self.inset)
            .ignoresSafeArea(edges: .bottom)
        }
        .background {
          // The system sidebar material can't be removed on macOS, so the margin is covered with paper: the card then floats on
          // the same surface as the manuscript.
          ZStack {
            Color.paper.ignoresSafeArea()
            card
              .fill(.regularMaterial)
              .overlay { card.strokeBorder(Color.rule, lineWidth: 0.5) }
              .padding([.horizontal, .bottom], Self.inset)
              .ignoresSafeArea(edges: .bottom)
          }
        }
    }
  }
}
