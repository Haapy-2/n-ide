import SwiftUI

/// Header row of a sidebar panel: symbol, title and chevron fold the panel; `accessory` sits at the right end (e.g. `+`).
struct SidebarPanelHeader<Accessory: View>: View {
  let title: String
  let systemImage: String
  @Binding var expanded: Bool
  @ViewBuilder let accessory: Accessory

  /// Measured from this header's own left edge: it sits outside the list, whose rows start further in.
  @State private var headerInset: CGFloat?

  var body: some View {
    HStack(spacing: 6) {
      Button {
        expanded.toggle()
      } label: {
        HStack(spacing: 6) {
          Image(systemName: systemImage)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.mutedInk)
            .frame(width: 14)
          Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.mutedInk)
          Spacer(minLength: 4)
          Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.mutedInk)
            .rotationEffect(.degrees(expanded ? 90 : 0))
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(.isHeader)
      .accessibilityValue(expanded ? "펼침" : "접힘")
      accessory
    }
    .padding(.horizontal, TrafficLightOffsetReader.contentInset(for: headerInset))
    .padding(.vertical, 7)
    .background(TrafficLightOffsetReader { headerInset = $0 })
  }
}
