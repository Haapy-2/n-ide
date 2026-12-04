import SwiftUI

/// Sidebar look (Settings › General › 사이드바). Order is the order in Settings.
enum SidebarStyle: String, CaseIterable {
  /// Rounded glass panel floating inside the window (docs/mockups/jieum.html)
  case card
  /// System split-view sidebar, full window height with a divider
  case edge

  var title: String {
    switch self {
    case .card: "카드"
    case .edge: "엣지"
    }
  }
}

/// Card style: covers the system sidebar background with paper and draws a rounded glass panel on it, from the window top so
/// the traffic lights and the sidebar toggle sit inside the card as in the mockup.
/// No inset on the trailing side, as in the mockup: the toolbar pins the toggle near the column's right edge, and an inset
/// there would put the card border through it. The card's right edge meets the paper of the editor instead.
struct SidebarCardBackground: ViewModifier {
  let style: SidebarStyle

  private static let insets = EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 0)
  private static let cornerRadius: CGFloat = 12
  // Spacing measured from the mockup's `.sidebar`.
  /// How far the traffic lights and the sidebar toggle sit below the toolbar centre
  static let topRowDrop: CGFloat = 7
  /// Between the toolbar and the first section
  private static let contentTop: CGFloat = 10
  /// Under the last section: card inset 8 + inner padding 10
  private static let contentBottom: CGFloat = 18

  private var card: RoundedRectangle {
    RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
  }

  func body(content: Content) -> some View {
    styled(content)
      // Outside the switch so one probe lives through style changes and can bring the line back.
      .background(SplitDividerVisibility(isHidden: style == .card))
  }

  @ViewBuilder
  private func styled(_ content: Content) -> some View {
    switch style {
    case .edge:
      content
    case .card:
      content
        .padding(.top, Self.contentTop)
        .padding(.bottom, Self.contentBottom)
        // Section dividers run edge to edge; clipping stops them at the card border.
        .mask {
          card
            .padding(Self.insets)
            .ignoresSafeArea()
        }
        .background {
          // The system sidebar material can't be removed on macOS, so the margin is covered with paper: the card then floats on
          // the same surface as the manuscript.
          ZStack {
            Color.paper.ignoresSafeArea()
            card
              .fill(.regularMaterial)
              .overlay { card.strokeBorder(Color.rule, lineWidth: 0.5) }
              .padding(Self.insets)
              .ignoresSafeArea()
          }
        }
    }
  }
}
