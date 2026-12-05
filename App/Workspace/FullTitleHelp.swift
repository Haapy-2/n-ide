import SwiftUI

/// Tooltip with the whole title on one-line sidebar rows, so a title cut off with "…" can still be read.
/// Short titles always fit even at the narrowest sidebar (200pt), and a tooltip repeating fully visible text is noise.
struct FullTitleHelp: ViewModifier {
  let title: String

  /// About how many 13pt Hangul syllables fit in a row at the narrowest sidebar, after number and count.
  private static let alwaysFits = 7

  func body(content: Content) -> some View {
    if title.count > Self.alwaysFits {
      content.help(title)
    } else {
      content
    }
  }
}

extension View {
  func fullTitleHelp(_ title: String) -> some View { modifier(FullTitleHelp(title: title)) }
}
