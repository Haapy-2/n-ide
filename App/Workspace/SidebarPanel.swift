import SwiftUI

/// One collapsible sidebar panel (decision 31·53): a header that opens and closes it, and a drag handle for its height.
/// Open/closed and the height are remembered on this Mac. A closed panel builds nothing.
/// Panels above the episode list put the handle below them (drag down to grow); the picture panel below puts it above.
struct SidebarPanel<Content: View, Accessory: View>: View {
  enum Edge { case above, below }

  let title: String
  let systemImage: String
  /// Where the episode list is, so where the handle goes.
  let listEdge: Edge
  @AppStorage private var expanded: Bool
  @AppStorage private var height: Double
  @ViewBuilder let accessory: Accessory
  @ViewBuilder let content: Content

  @State private var dragStartHeight: Double?
  /// Measured from this header's own left edge: it sits outside the list, whose rows start further in.
  @State private var headerInset: CGFloat?
  /// Height while dragging; written to the setting once on release rather than every frame.
  @State private var dragHeight: Double?
  /// Height the panel actually got. Can be less than asked for when the window is short.
  @State private var shownHeight: Double?
  private static var minHeight: Double { 80 }

  init(
    _ title: String, systemImage: String, listEdge: Edge, expandedKey: String, heightKey: String, defaultHeight: Double,
    @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content
  ) {
    self.title = title
    self.systemImage = systemImage
    self.listEdge = listEdge
    _expanded = AppStorage(wrappedValue: false, expandedKey)
    _height = AppStorage(wrappedValue: defaultHeight, heightKey)
    self.accessory = accessory()
    self.content = content()
  }

  var body: some View {
    VStack(spacing: 0) {
      if listEdge == .above {
        if expanded { resizeHandle } else { Divider().opacity(0.5) }
      }
      header
      if expanded {
        content
          .frame(minHeight: Self.minHeight, maxHeight: max(dragHeight ?? height, Self.minHeight))
          .onGeometryChange(for: Double.self) { $0.size.height } action: { shownHeight = $0 }
      }
      if listEdge == .below {
        if expanded { resizeHandle } else { Divider().opacity(0.5) }
      }
    }
  }

  private var header: some View {
    HStack(spacing: 6) {
      Button {
        expanded.toggle()
      } label: {
        HStack(spacing: 6) {
          Image(systemName: systemImage)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.inkMuted)
            .frame(width: 14)
          Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.inkMuted)
          Spacer(minLength: 4)
          Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Color.inkMuted)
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

  /// The line is the visible divider; the hit area is a few points taller.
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
            let delta = listEdge == .above ? -value.translation.height : value.translation.height
            dragHeight = max(start + delta, Self.minHeight)
          }
          .onEnded { _ in
            // What fit, not how far the pointer went: dragging past the edge shouldn't leave a dead zone next time.
            if let dragHeight { height = min(dragHeight, shownHeight ?? dragHeight) }
            dragHeight = nil
            dragStartHeight = nil
          })
  }
}

extension SidebarPanel where Accessory == EmptyView {
  init(
    _ title: String, systemImage: String, listEdge: Edge, expandedKey: String, heightKey: String, defaultHeight: Double,
    @ViewBuilder content: () -> Content
  ) {
    self.init(
      title, systemImage: systemImage, listEdge: listEdge, expandedKey: expandedKey, heightKey: heightKey,
      defaultHeight: defaultHeight, accessory: { EmptyView() }, content: content)
  }
}
