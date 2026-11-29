import SwiftUI

/// Sidebar split into sections, not tabs (decision 53): episodes on top, the picture panel below.
/// The picture panel starts closed; open/closed and its height are remembered on this Mac. A closed panel builds nothing.
struct SidebarSections<Episodes: View, Images: View>: View {
  @ViewBuilder let episodes: Episodes
  @ViewBuilder let images: Images

  @AppStorage(AppSettingKey.imagePanelExpanded) private var expanded = false
  @AppStorage(AppSettingKey.imagePanelHeight) private var height = 220.0
  @State private var dragStartHeight: Double?
  /// Measured from this header's own left edge: it sits outside the list, whose rows start further in.
  @State private var headerInset: CGFloat?
  /// Height while dragging; written to the setting once on release rather than every frame.
  @State private var dragHeight: Double?
  /// Height the panel actually got. Can be less than asked for when the window is short.
  @State private var shownHeight: Double?
  private static var minHeight: Double { 80 }

  // No GeometryReader for the window height: it adds a layout pass to every launch (about 20 ms).
  // Instead the panel has layout priority up to its asked height, and the episode list keeps a minimum.
  var body: some View {
    VStack(spacing: 0) {
      episodes
        .frame(minHeight: 120, maxHeight: .infinity)
      if expanded { resizeHandle } else { Divider().opacity(0.5) }
      header
      if expanded {
        images
          .frame(minHeight: Self.minHeight, maxHeight: max(dragHeight ?? height, Self.minHeight))
          .onGeometryChange(for: Double.self) { $0.size.height } action: { shownHeight = $0 }
          // Must stay the outermost modifier: a stack reads priority only from its direct child.
          .layoutPriority(1)
      }
    }
  }

  private var header: some View {
    Button {
      expanded.toggle()
    } label: {
      HStack(spacing: 6) {
        Text("그림")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(Color.inkMuted)
        Spacer(minLength: 4)
        Image(systemName: "chevron.right")
          .font(.system(size: 9, weight: .semibold))
          .foregroundStyle(Color.inkMuted)
          .rotationEffect(.degrees(expanded ? 90 : 0))
      }
      .padding(.horizontal, TrafficLightOffsetReader.contentInset(for: headerInset))
      .padding(.vertical, 7)
      .contentShape(Rectangle())
      .background(TrafficLightOffsetReader { headerInset = $0 })
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(.isHeader)
    .accessibilityValue(expanded ? "펼침" : "접힘")
  }

  /// Drag up to grow the panel. The line is the visible divider; the hit area is a few points taller.
  private var resizeHandle: some View {
    Divider()
      .opacity(0.5)
      .padding(.vertical, 3)
      .contentShape(Rectangle())
      .pointerStyle(.rowResize)
      .gesture(
        // Global space: the handle itself moves while dragging, so local translation would jitter.
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
          .onChanged { value in
            let start = dragStartHeight ?? shownHeight ?? height
            dragStartHeight = start
            dragHeight = max(start - value.translation.height, Self.minHeight)
          }
          .onEnded { _ in
            // What fit, not how far the pointer went: dragging past the top shouldn't leave a dead zone next time.
            if let dragHeight { height = min(dragHeight, shownHeight ?? dragHeight) }
            dragHeight = nil
            dragStartHeight = nil
          })
  }
}
